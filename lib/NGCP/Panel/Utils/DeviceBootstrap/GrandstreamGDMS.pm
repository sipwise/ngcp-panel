package NGCP::Panel::Utils::DeviceBootstrap::GrandstreamGDMS;

use strict;
use warnings;

use Moo;
use Data::UUID;
use Digest::MD5 qw/md5_hex/;
use Digest::SHA qw/sha256_hex/;
use Encode qw/encode/;
use HTTP::Request;
use HTTP::Request::Common qw/POST/;
use JSON qw/encode_json decode_json/;
use Time::HiRes qw/time/;
use URI;

extends 'NGCP::Panel::Utils::DeviceBootstrap::VendorREST';

my $API_VERSION = 'v1.0.0';
my $DEFAULT_SERVER = 'eu.gdms.cloud';
my $HTTP_TIMEOUT = 25;
my $TOKEN_EXPIRY_MARGIN = 300;

# access tokens of this process, to limit the GDMS calls
my %TOKEN_CACHE;

# P212 "Config Upgrade Via"
my %CONFIG_PROTOCOL = (
    tftp  => 0,
    http  => 1,
    https => 2,
    ftp   => 3,
    ftps  => 4,
);

my %ERROR_TEXT = (
    14007 => 'account not bound to a default organization',
    14009 => 'organization not bound',
    20002 => 'site does not exist',
    30000 => 'device is empty',
    30003 => 'device serial number is empty',
    30004 => 'invalid device serial number',
    30007 => 'device MAC already exists',
    30010 => 'device serial number does not match',
    30011 => 'device belongs to another GDMS account',
    30012 => 'device model not supported',
    30014 => 'device MAC does not exist',
    30016 => 'site is empty',
    30050 => 'device does not belong to the organization',
    40000 => 'signature missing',
    40001 => 'timestamp missing',
    40002 => 'invalid timestamp',
    40003 => 'invalid signature',
    50005 => 'invalid parameter',
    50007 => 'invalid MAC',
    80002 => 'XML config format error',
);

sub ssl_vendor_key {
    return 'grandstream_gdms';
}

sub register_model {
    return '';
}

sub register {
    my ($self) = @_;
    $self->_init('register');
    my $mac = $self->content_params->{mac};
    my $mac_old = $self->content_params->{mac_old};

    my $err = $self->_login();
    return $err if $err;

    if ($self->_serial_number) {
        $err = $self->_add_device($mac);
        return $err if $err;
    }
    $err = $self->_push_config($mac);
    return $err if $err;

    # the old MAC is deleted only if it had a serial number
    if ($mac_old && $mac_old ne $mac && $self->_serial_number('old')) {
        return $self->_delete_device($mac_old);
    }
    return '';
}

sub unregister {
    my ($self) = @_;
    $self->_init('unregister');
    my $mac = $self->content_params->{mac};

    # devices without a serial number were added to GDMS by the operator,
    # not by us, so they stay in the GDMS inventory
    unless ($self->_serial_number) {
        $self->_log_debug('skip delete, no serial number', { mac => $mac });
        return '';
    }
    my $err = $self->_login();
    return $err if $err;
    return $self->_delete_device($mac);
}

# signature = sha256("&k1=v1&k2=v2...&" [. sha256(body) . "&"]), keys sorted,
# params are the query params plus access_token, client_id, client_secret
# and timestamp; form uploads add their fields with files as md5 of content
sub gdms_signature {
    my ($params, $body) = @_;
    my $str = '&' . join('&', map { "$_=$params->{$_}" } sort keys %$params) . '&';
    if (defined $body && length $body) {
        $str .= sha256_hex($body) . '&';
    }
    return sha256_hex($str);
}

sub gdms_password_hash {
    my ($password) = @_;
    return sha256_hex(md5_hex(encode('UTF-8', $password // '')));
}

# P212/P237 pointing the phone to the bootstrap URI of this device:
# P237 is the URI without scheme and with the MAC as last path segment
sub gdms_config_server {
    my ($uri, $mac) = @_;
    my ($scheme, $rest) = $uri =~ m{^([a-z]+)://(.+)$}i;
    unless ($scheme) {
        ($scheme, $rest) = ('http', $uri);
    }
    $rest =~ s{/+$}{};
    my $mac_lc = lc $mac;
    $rest .= "/$mac_lc" unless $rest =~ m{/\Q$mac_lc\E$}i;
    return {
        P212 => $CONFIG_PROTOCOL{lc $scheme} // $CONFIG_PROTOCOL{http},
        P237 => $rest,
    };
}

sub gdms_config_xml {
    my ($mac, $values) = @_;
    my $config = join('', map {
        sprintf("    <%s>%s</%s>\n", $_, _xml_escape($values->{$_}), $_)
    } sort keys %$values);
    return qq{<?xml version="1.0" encoding="UTF-8"?>\n}
         . qq{<gs_provision version="1">\n}
         . qq{  <mac>$mac</mac>\n}
         . qq{  <config version="1">\n}
         . $config
         . qq{  </config>\n}
         . qq{</gs_provision>\n};
}

sub gdms_clear_token_cache {
    %TOKEN_CACHE = ();
    return;
}

sub gdms_default_site_id {
    my ($sites) = @_;
    my @queue = @{$sites // []};
    my $first;
    while (my $site = shift @queue) {
        next unless ref $site eq 'HASH';
        $first //= $site->{id};
        return $site->{id} if $site->{isDefault};
        push @queue, @{$site->{children} // []};
    }
    return $first;
}

sub _xml_escape {
    my ($str) = @_;
    $str //= '';
    $str =~ s/&/&amp;/g;
    $str =~ s/</&lt;/g;
    $str =~ s/>/&gt;/g;
    return $str;
}

sub _init {
    my ($self, $action) = @_;
    my $c = $self->params->{c};
    $self->init_content_params();
    $self->{_tx_id} = $c->stash->{api_request_tx_id} //
                      uc Data::UUID->create_str() =~ s/-//gr;
    $self->_ua->timeout($HTTP_TIMEOUT);
    $self->_log_debug("GDMS $action", {
        mac => $self->content_params->{mac},
        mac_old => $self->content_params->{mac_old},
        sn => $self->_serial_number,
    });
    return;
}

sub _serial_number {
    my ($self, $which) = @_;
    my $sn = $self->params->{($which // '') eq 'old' ? 'serial_number_old' : 'serial_number'};
    return (defined $sn && $sn =~ /\S/) ? $sn : undef;
}

sub _redirect_param {
    my ($self, $name) = @_;
    my $value = ($self->params->{redirect_params} // {})->{$name};
    return (defined $value && $value =~ /\S/) ? $value : undef;
}

sub _server {
    my ($self) = @_;
    my $server = $self->_redirect_param('server') // $DEFAULT_SERVER;
    $server =~ s{^https?://}{}i;
    $server =~ s{/.*$}{};
    return $server;
}

sub _base_url {
    my ($self) = @_;
    return 'https://' . $self->_server . '/oapi';
}

sub _org_id {
    my ($self) = @_;
    my $org_id = $self->_redirect_param('org_id');
    return (defined $org_id && $org_id =~ /^\s*(\d+)\s*$/) ? 0 + $1 : undef;
}

sub _login {
    my ($self, %opts) = @_;
    my $credentials = $self->params->{credentials} // {};
    my %auth = (
        username      => $credentials->{user},
        password      => $credentials->{password},
        client_id     => $self->_redirect_param('client_id'),
        client_secret => $self->_redirect_param('client_secret'),
    );
    my @missing = grep { !(defined $auth{$_} && length $auth{$_}) } sort keys %auth;
    if (@missing) {
        return $self->_error('login', 'missing GDMS ' . join(', ', @missing));
    }

    my $cache_key = sha256_hex(encode('UTF-8', join("\0",
        $self->_server, @auth{qw/username password client_id client_secret/})));
    $self->{_gdms_cache_key} = $cache_key;
    my $cached = $TOKEN_CACHE{$cache_key};
    if (!$opts{force} && $cached && $cached->{expires_at} > time() + $TOKEN_EXPIRY_MARGIN) {
        $self->{_gdms_auth} = {
            access_token  => $cached->{access_token},
            client_id     => $auth{client_id},
            client_secret => $auth{client_secret},
        };
        $self->{_gdms_token_cached} = 1;
        $self->_log_debug('GDMS login, using cached token', {});
        return '';
    }
    delete $TOKEN_CACHE{$cache_key};

    my $url = $self->_base_url . '/oauth/token';
    $self->_log_debug('GDMS login', { url => $url });
    my $res = $self->_ua->request(POST $url, [
        grant_type    => 'password',
        username      => $auth{username},
        password      => gdms_password_hash($auth{password}),
        client_id     => $auth{client_id},
        client_secret => $auth{client_secret},
    ]);
    my $data = eval { decode_json($res->decoded_content) };
    if ($res->is_success && ref $data eq 'HASH' && $data->{access_token}) {
        $self->{_gdms_auth} = {
            access_token  => $data->{access_token},
            client_id     => $auth{client_id},
            client_secret => $auth{client_secret},
        };
        $self->{_gdms_token_cached} = 0;
        my $expires_in = $data->{expires_in};
        $TOKEN_CACHE{$cache_key} = {
            access_token => $data->{access_token},
            expires_at   => time() + ((defined $expires_in && $expires_in =~ /^\d+$/) ? $expires_in : 3600),
        };
        return '';
    }
    my $reason = (ref $data eq 'HASH')
        ? ($data->{error_description} // $data->{error} // $data->{msg})
        : undef;
    return $self->_error('login', $reason // $res->status_line);
}

sub _signed_uri {
    my ($self, $path, $sign_params, $body) = @_;
    my $auth = $self->{_gdms_auth};
    my $timestamp = int(time() * 1000);
    my $signature = gdms_signature({
        %{$sign_params // {}},
        access_token  => $auth->{access_token},
        client_id     => $auth->{client_id},
        client_secret => $auth->{client_secret},
        timestamp     => $timestamp,
    }, $body);
    my $uri = URI->new($self->_base_url . "/$API_VERSION/$path");
    $uri->query_form(
        access_token => $auth->{access_token},
        timestamp    => $timestamp,
        signature    => $signature,
    );
    return $uri;
}

sub _api_json {
    my ($self, $op, $path, $content) = @_;
    my $body = encode_json($content);
    $self->_log_debug("GDMS $op request", { path => $path, data => $body });
    return $self->_request($op, sub {
        my $req = HTTP::Request->new(POST => $self->_signed_uri($path, undef, $body));
        $req->content_type('application/json');
        $req->content($body);
        return $req;
    });
}

sub _api_get {
    my ($self, $op, $path, $query) = @_;
    $self->_log_debug("GDMS $op request", { path => $path, data => $self->data_to_str($query) });
    return $self->_request($op, sub {
        my $uri = $self->_signed_uri($path, $query);
        $uri->query_form($uri->query_form, %{$query // {}});
        return HTTP::Request->new(GET => $uri);
    });
}

sub _api_xml {
    my ($self, $op, $path, $fields, $xml) = @_;
    $self->_log_debug("GDMS $op request", {
        path => $path, data => $self->data_to_str({ %$fields, xml => $xml }) });
    return $self->_request($op, sub {
        my $uri = $self->_signed_uri($path, { %$fields, xml => md5_hex($xml) });
        return POST $uri,
            Content_Type => 'form-data',
            Content => [
                %$fields,
                xml => [ undef, 'config.xml',
                         'Content-Type' => 'application/xml',
                         Content => $xml ],
            ];
    });
}

sub _request {
    my ($self, $op, $build) = @_;
    my ($data, $reason, $auth_failed) = $self->_send($op, $build->());
    if ($auth_failed && $self->{_gdms_token_cached}) {
        $self->_log_debug('GDMS cached token refused, login again', {});
        my $err = $self->_login(force => 1);
        return (undef, $err) if $err;
        ($data, $reason) = $self->_send($op, $build->());
    }
    return (undef, $self->_error($op, $reason)) if defined $reason;
    return ($data, '');
}

sub _send {
    my ($self, $op, $req) = @_;
    my $res = $self->_ua->request($req);
    my $content = $res->decoded_content // '';
    my $data = eval { decode_json($content) };
    $self->_log_debug("GDMS $op response", {
        status => $res->status_line, data => $self->data_to_str($content) });
    my $code = (ref $data eq 'HASH') ? ($data->{retCode} // '') : '';
    my $auth_failed = ($res->code == 401 || $code eq '401') ? 1 : 0;
    unless (ref $data eq 'HASH') {
        return (undef, ($res->is_success ? 'invalid response' : $res->status_line), $auth_failed);
    }
    unless ($res->is_success) {
        return (undef, $data->{error_description} // $data->{msg} // $res->status_line, $auth_failed);
    }
    if ($code ne '0') {
        return (undef, _code_text($code, $data->{msg}), $auth_failed);
    }
    return ($data, undef, 0);
}

sub _code_text {
    my ($code, $msg) = @_;
    my $text = $ERROR_TEXT{$code} // $msg;
    return (defined $text && length $text) ? "$text ($code)" : "error $code";
}

sub _batch_items {
    my ($data, $name) = @_;
    my $result = ref $data eq 'HASH' ? $data->{data} : undef;
    my $items = ref $result eq 'HASH' ? $result->{$name} : undef;
    return ref $items eq 'ARRAY' ? $items : [];
}

sub _batch_error {
    my ($self, $op, $items, $ignore) = @_;
    foreach my $item (@{$items // []}) {
        next unless ref $item eq 'HASH';
        my $code = $item->{errorMsg} // '';
        next if $ignore->{$code};
        return $self->_error($op, ($item->{mac} // '') . ': ' . _code_text($code));
    }
    return '';
}

sub _site_id {
    my ($self) = @_;
    my $site_id = $self->_redirect_param('site_id');
    return 0 + $1 if defined $site_id && $site_id =~ /^\s*(\d+)\s*$/;

    my $org_id = $self->_org_id;
    my ($data, $err) = $self->_api_get('site list', 'site/list',
        defined $org_id ? { orgId => $org_id } : {});
    return (undef, $err) if $err;
    my $sites = ref $data->{data} eq 'HASH' ? $data->{data}->{result} : $data->{data};
    my $id = gdms_default_site_id(ref $sites eq 'ARRAY' ? $sites : []);
    return (undef, $self->_error('site list', 'no site found')) unless defined $id;
    return (0 + $id, '');
}

sub _add_device {
    my ($self, $mac) = @_;
    my ($site_id, $err) = $self->_site_id();
    return $err if $err;
    my $org_id = $self->_org_id;
    my $data;
    ($data, $err) = $self->_api_json('add device', 'device/add', [{
        mac => $mac,
        sn => $self->_serial_number,
        siteId => $site_id,
        defined $org_id ? (orgId => $org_id) : (),
    }]);
    return $err if $err;
    # 30007: already added to this account
    return $self->_batch_error('add device', _batch_items($data, 'errorDeviceList'), { 30007 => 1 });
}

sub _delete_device {
    my ($self, $mac) = @_;
    my $org_id = $self->_org_id;
    my ($data, $err) = $self->_api_json('delete device', 'device/delete', {
        macList => [$mac],
        defined $org_id ? (orgId => $org_id) : (),
    });
    return $err if $err;
    # 30000/30014: not (or no longer) in this account
    return $self->_batch_error('delete device', _batch_items($data, 'errorMacList'),
        { 30000 => 1, 30014 => 1 });
}

sub _push_config {
    my ($self, $mac) = @_;
    my $org_id = $self->_org_id;
    my $xml = gdms_config_xml($mac,
        gdms_config_server($self->content_params->{uri}, $mac));
    my (undef, $err) = $self->_api_xml('push config', 'device/config/xml', {
        mac => $mac,
        applyConfig => 'true',
        defined $org_id ? (orgId => $org_id) : (),
    }, $xml);
    return $err;
}

sub _error {
    my ($self, $op, $reason) = @_;
    my $msg = "GDMS $op failed: $reason";
    $self->params->{c}->log->error($self->to_log({
        name => 'Grandstream GDMS', tx_id => $self->{_tx_id}, msg => $msg }));
    return $msg;
}

sub _log_debug {
    my ($self, $name, $data) = @_;
    $self->params->{c}->log->debug($self->to_log({
        name => $name, tx_id => $self->{_tx_id},
        map { ($_ => $data->{$_}) } grep { defined $data->{$_} } keys %$data }));
    return;
}

1;

=head1 NAME

NGCP::Panel::Utils::DeviceBootstrap::GrandstreamGDMS

=head1 DESCRIPTION

Redirect Grandstream devices to the NGCP bootstrap URI through the
Grandstream Device Management System (GDMS) API.

On register, the device is added to the GDMS account when it has a serial
number (GDMS requires MAC and S/N), then a per device configuration with
the config server path (P237) and protocol (P212) is pushed to GDMS.
Devices without a serial number must have been added to GDMS by the
operator. On a MAC change, the old MAC is deleted from GDMS last, and only
if it had a serial number. On unregister, only devices with a serial
number are deleted from GDMS.

=head1 LICENSE

This library is free software. You can redistribute it and/or modify
it under the same terms as Perl itself.

=cut
# vim: set tabstop=4 expandtab:
