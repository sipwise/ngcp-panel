use strict;
use warnings;

use Test::More;
use HTTP::Response;
use JSON qw(decode_json encode_json);
use Digest::MD5 qw(md5_hex);
use URI;

use_ok('NGCP::Panel::Utils::DeviceBootstrap::GrandstreamGDMS');

my $GDMS = 'NGCP::Panel::Utils::DeviceBootstrap::GrandstreamGDMS';

# reference values computed with an independent implementation
is(NGCP::Panel::Utils::DeviceBootstrap::GrandstreamGDMS::gdms_signature({
        access_token => '3062ed5f-a029-42fb-b555-ae07deb24853',
        client_id => '100000',
        client_secret => 'bmHRcQsWjs47SRd7zKxggy392KfSz28e',
        timestamp => '1570615320000',
        search => 'my',
    }),
    '57d353bd7a847af65736dad6f6a5fae54e0a950484588883c96015669618711d',
    'signature without body');
is(NGCP::Panel::Utils::DeviceBootstrap::GrandstreamGDMS::gdms_signature({
        access_token => '3062ed5f-a029-42fb-b555-ae07deb24853',
        client_id => '100000',
        client_secret => 'bmHRcQsWjs47SRd7zKxggy392KfSz28e',
        timestamp => '1570615320000',
        search => 'my',
    }, '{"macList":["000B82CB4CF0"]}'),
    'e3fc0b1e76985112a0bcc76016de18524e765d6ca3db5d81065009d8ee9fa8cc',
    'signature with body');
is(NGCP::Panel::Utils::DeviceBootstrap::GrandstreamGDMS::gdms_password_hash('p@ss'),
    'b66476a24d36ae6dc806433a1f71e8a03c27d776f0f5d832f5bd9fec1d2c2e9e',
    'password hash is sha256(md5(password))');

is_deeply(NGCP::Panel::Utils::DeviceBootstrap::GrandstreamGDMS::gdms_config_server(
        'http://prov.example.org:1445/device/autoprov/bootstrap/', '000B82CB4CF0'),
    { P212 => 1, P237 => 'prov.example.org:1445/device/autoprov/bootstrap/000b82cb4cf0' },
    'config server for http bootstrap uri');
is_deeply(NGCP::Panel::Utils::DeviceBootstrap::GrandstreamGDMS::gdms_config_server(
        'https://prov.example.org/boot/000b82cb4cf0', '000B82CB4CF0'),
    { P212 => 2, P237 => 'prov.example.org/boot/000b82cb4cf0' },
    'config server for https uri already ending with the mac');

like(NGCP::Panel::Utils::DeviceBootstrap::GrandstreamGDMS::gdms_config_xml('000B82CB4CF0',
        { P212 => 1, P237 => 'a/b?x=1&y=<2>' }),
    qr{<mac>000B82CB4CF0</mac>\n  <config version="1">\n    <P212>1</P212>\n    <P237>a/b\?x=1&amp;y=&lt;2&gt;</P237>\n  </config>},
    'config xml with escaped values');

is(NGCP::Panel::Utils::DeviceBootstrap::GrandstreamGDMS::gdms_default_site_id([
        { id => 1, isDefault => 0, children => [ { id => 3, isDefault => 1 } ] },
        { id => 2, isDefault => 0 },
    ]), 3, 'default site found in the tree');
is(NGCP::Panel::Utils::DeviceBootstrap::GrandstreamGDMS::gdms_default_site_id([
        { id => 5, isDefault => 0 },
    ]), 5, 'first site used when none is the default');

# mocked Catalyst context and user agent
{
    package Mock::Log;
    sub new { return bless { error => [] }, shift }
    sub debug { }
    sub info { }
    sub error { my ($self, $msg) = @_; push @{$self->{error}}, $msg; return }
}
{
    package Mock::C;
    sub new {
        return bless {
            log => Mock::Log->new,
            stash => { api_request_tx_id => 'TX1' },
            config => { deviceprovisioning => { host => 'prov.example.org' } },
        }, shift;
    }
    sub log { return $_[0]{log} }
    sub stash { return $_[0]{stash} }
    sub config { return $_[0]{config} }
}
{
    package Mock::UA;
    sub new { my ($class, @responses) = @_; return bless { queue => [@responses], requests => [] }, $class }
    sub timeout { }
    sub request {
        my ($self, $req) = @_;
        push @{$self->{requests}}, $req;
        my $res = shift @{$self->{queue}} or die "unexpected request " . $req->uri . "\n";
        return $res;
    }
}

sub json_res {
    my ($data, $code) = @_;
    my $res = HTTP::Response->new($code // 200);
    $res->content(encode_json($data));
    $res->content_type('application/json');
    return $res;
}

my $token_res = json_res({ access_token => 'tok-1', token_type => 'bearer', expires_in => 3600 });

sub processor {
    my (%args) = @_;
    NGCP::Panel::Utils::DeviceBootstrap::GrandstreamGDMS::gdms_clear_token_cache()
        unless $args{keep_cache};
    my $ua = Mock::UA->new(@{$args{responses} // []});
    my $p = $GDMS->new(
        _ua => $ua,
        params => {
            c => Mock::C->new,
            bootstrap_method => 'redirect_grandstream_gdms',
            redirect_uri => '',
            vendor => 'Grandstream',
            credentials => { user => 'gdms-user', password => 'p@ss' },
            redirect_params => {
                client_id => '100000',
                client_secret => 'secret',
                server => 'eu.gdms.cloud',
                org_id => '',
                site_id => '',
                %{$args{redirect_params} // {}},
            },
            mac => '000b82cb4cf0',
            %{$args{params} // {}},
        },
    );
    return ($p, $ua);
}

# verify that the signature matches the sent parameters and body
sub check_signed {
    my ($req, $path, $name, $token) = @_;
    my $uri = URI->new($req->uri);
    is($uri->scheme . '://' . $uri->host . $uri->path, "https://eu.gdms.cloud/oapi/v1.0.0/$path", "$name: url");
    my %q = $uri->query_form;
    my $sig = delete $q{signature};
    my %p = (%q, client_id => '100000', client_secret => 'secret');
    my $body;
    if (($req->header('Content-Type') // '') =~ m{^multipart/form-data}) {
        foreach my $part ($req->parts) {
            my ($name) = ($part->header('Content-Disposition') // '') =~ /name="([^"]+)"/;
            $p{$name} = $name eq 'xml' ? md5_hex($part->content) : $part->content;
        }
    } else {
        $body = $req->content;
    }
    is($sig, NGCP::Panel::Utils::DeviceBootstrap::GrandstreamGDMS::gdms_signature(\%p, $body),
        "$name: signature");
    is($q{access_token}, $token // 'tok-1', "$name: access token");
    return;
}

sub form_parts {
    my ($req) = @_;
    my %parts;
    foreach my $part ($req->parts) {
        my ($name) = ($part->header('Content-Disposition') // '') =~ /name="([^"]+)"/;
        $parts{$name} = $part->content;
    }
    return \%parts;
}

{
    my ($p, $ua) = processor(
        params => { serial_number => 'SN123' },
        responses => [
            $token_res,
            json_res({ retCode => 0, msg => '', data => { result => [
                { id => 10, isDefault => 0, children => [ { id => 11, isDefault => 1 } ] } ] } }),
            json_res({ retCode => 0, msg => '', data => { total => 1, success => 1, failure => 0, errorDeviceList => [] } }),
            json_res({ retCode => 0, msg => '', data => '' }),
        ],
    );
    is($p->register, '', 'register with serial number succeeds');
    my @r = @{$ua->{requests}};
    is(scalar @r, 4, 'token, site list, add, config');
    is($r[0]->uri, 'https://eu.gdms.cloud/oapi/oauth/token', 'token url');
    my %form = URI->new('?' . $r[0]->content)->query_form;
    is_deeply(\%form, {
        grant_type => 'password', username => 'gdms-user',
        password => 'b66476a24d36ae6dc806433a1f71e8a03c27d776f0f5d832f5bd9fec1d2c2e9e',
        client_id => '100000', client_secret => 'secret',
    }, 'token request parameters');
    is($r[1]->method, 'GET', 'site list is a GET');
    check_signed($r[1], 'site/list', 'site list');
    check_signed($r[2], 'device/add', 'add');
    is_deeply(decode_json($r[2]->content),
        [ { mac => '000B82CB4CF0', sn => 'SN123', siteId => 11 } ], 'add device body');
    check_signed($r[3], 'device/config/xml', 'config');
    my $parts = form_parts($r[3]);
    is($parts->{mac}, '000B82CB4CF0', 'config mac');
    is($parts->{applyConfig}, 'true', 'config applied');
    like($parts->{xml}, qr{<P212>1</P212>}, 'config P212 http');
    like($parts->{xml}, qr{<P237>prov\.example\.org:1445/device/autoprov/bootstrap/000b82cb4cf0</P237>},
        'config P237 bootstrap uri with mac');
}

{
    my ($p, $ua) = processor(
        responses => [ $token_res, json_res({ retCode => 0, msg => '', data => '' }) ],
    );
    is($p->register, '', 'register without serial number succeeds');
    is(scalar @{$ua->{requests}}, 2, 'without serial number only token and config');
    like($ua->{requests}[1]->uri, qr{/device/config/xml\?}, 'config pushed');
}

my $add_ok = sub { json_res({ retCode => 0, msg => '', data => { total => 1, success => 1, failure => 0, errorDeviceList => [] } }) };
my $delete_ok = sub { json_res({ retCode => 0, msg => '', data => { total => 1, success => 1, failure => 0, errorMacList => [] } }) };
my $push_ok = sub { json_res({ retCode => 0, msg => '', data => '' }) };

{
    my ($p, $ua) = processor(
        params => { serial_number => 'SN124', serial_number_old => 'SN123',
                    mac => '000b82cb4cf1', mac_old => '000b82cb4cf0' },
        redirect_params => { site_id => '42', org_id => '7' },
        responses => [ $token_res, $add_ok->(), $push_ok->(), $delete_ok->() ],
    );
    is($p->register, '', 'register with mac change succeeds');
    my @r = @{$ua->{requests}};
    is(scalar @r, 4, 'token, add, config, delete old');
    is_deeply(decode_json($r[1]->content),
        [ { mac => '000B82CB4CF1', sn => 'SN124', siteId => 42, orgId => 7 } ], 'new mac added to the given site');
    is(form_parts($r[2])->{mac}, '000B82CB4CF1', 'config pushed for the new mac');
    is(form_parts($r[2])->{orgId}, 7, 'config with organization');
    check_signed($r[3], 'device/delete', 'delete old');
    is_deeply(decode_json($r[3]->content), { macList => ['000B82CB4CF0'], orgId => 7 },
        'old mac deleted last');
}

{
    my ($p, $ua) = processor(
        params => { serial_number => 'SN124', mac => '000b82cb4cf1', mac_old => '000b82cb4cf0' },
        redirect_params => { site_id => '42' },
        responses => [ $token_res, $add_ok->(), $push_ok->() ],
    );
    is($p->register, '', 'mac change, old mac without serial number');
    is(scalar @{$ua->{requests}}, 3, 'old mac added by the operator is not deleted');
}

{
    my ($p, $ua) = processor(
        params => { serial_number_old => 'SN123', mac => '000b82cb4cf1', mac_old => '000b82cb4cf0' },
        responses => [ $token_res, $push_ok->(), $delete_ok->() ],
    );
    is($p->register, '', 'mac change with the serial number cleared');
    my @r = @{$ua->{requests}};
    is(scalar @r, 3, 'token, config, delete old');
    is(form_parts($r[1])->{mac}, '000B82CB4CF1', 'config pushed for the new mac');
    is_deeply(decode_json($r[2]->content), { macList => ['000B82CB4CF0'] },
        'old mac added by NGCP is deleted');
}

{
    my ($p, $ua) = processor(
        params => { serial_number_old => 'SN123' },
        responses => [ $token_res, $push_ok->() ],
    );
    is($p->register, '', 'serial number cleared on the same mac');
    is(scalar @{$ua->{requests}}, 2, 'device stays in GDMS, only the config is pushed');
}

foreach my $failing (
        [ 'add', [ json_res({ retCode => 0, msg => '', data => { total => 1, success => 0, failure => 1,
            errorDeviceList => [ { mac => '000B82CB4CF1', errorMsg => '30012' } ] } }) ],
          'GDMS add device failed: 000B82CB4CF1: device model not supported (30012)', 2 ],
        [ 'config', [ $add_ok->(), json_res({ retCode => 80002, msg => 'xml error' }) ],
          'GDMS push config failed: XML config format error (80002)', 3 ]) {
    my ($step, $responses, $error, $count) = @$failing;
    my ($p, $ua) = processor(
        params => { serial_number => 'SN124', serial_number_old => 'SN123',
                    mac => '000b82cb4cf1', mac_old => '000b82cb4cf0' },
        redirect_params => { site_id => '42' },
        responses => [ $token_res, @$responses ],
    );
    is($p->register, $error, "mac change, $step fails");
    is(scalar @{$ua->{requests}}, $count, "$step fails: old mac not deleted");
}

{
    my ($p, $ua) = processor(
        params => { serial_number => 'SN123' },
        redirect_params => { site_id => '42' },
        responses => [
            $token_res,
            json_res({ retCode => 0, msg => '', data => { total => 1, success => 0, failure => 1,
                errorDeviceList => [ { mac => '000B82CB4CF0', errorMsg => '30007' } ] } }),
            json_res({ retCode => 0, msg => '', data => '' }),
        ],
    );
    is($p->register, '', 'device already in the account is accepted');
}

{
    my ($p, $ua) = processor(
        params => { serial_number => 'SN123' },
        redirect_params => { site_id => '42' },
        responses => [
            $token_res,
            json_res({ retCode => 0, msg => '', data => { total => 1, success => 0, failure => 1,
                errorDeviceList => [ { mac => '000B82CB4CF0', errorMsg => '30011' } ] } }),
        ],
    );
    is($p->register, 'GDMS add device failed: 000B82CB4CF0: device belongs to another GDMS account (30011)',
        'device of another account is an error');
}

{
    my ($p, $ua) = processor(
        responses => [ json_res({ error => 'invalid_client', error_description => 'Bad client credentials' }, 401) ],
    );
    is($p->register, 'GDMS login failed: Bad client credentials', 'login failure');
}

{
    my ($p, $ua) = processor(
        responses => [ $token_res, json_res({ retCode => 40003, msg => 'bad signature', data => undef }) ],
    );
    is($p->register, 'GDMS push config failed: invalid signature (40003)', 'api error code');
}

{
    my ($p, $ua) = processor(redirect_params => { client_secret => '' });
    is($p->register, 'GDMS login failed: missing GDMS client_secret', 'missing credentials');
    is(scalar @{$ua->{requests}}, 0, 'no request without credentials');
}

{
    my ($p, $ua) = processor();
    is($p->unregister, '', 'unregister without serial number');
    is(scalar @{$ua->{requests}}, 0, 'device without serial number is kept in GDMS');
}

{
    my ($p, $ua) = processor(
        params => { serial_number => 'SN123' },
        responses => [
            $token_res,
            json_res({ retCode => 0, msg => '', data => { total => 1, success => 0, failure => 1,
                errorMacList => [ { mac => '000B82CB4CF0', errorMsg => '30000' } ] } }),
        ],
    );
    is($p->unregister, '', 'unregister of a device not in GDMS');
    check_signed($ua->{requests}[1], 'device/delete', 'delete');
}

# token cache: one login per process while the token is valid
my $config_ok = sub { json_res({ retCode => 0, msg => '', data => '' }) };
{
    my ($p, $ua) = processor(responses => [ $token_res, $config_ok->() ]);
    is($p->register, '', 'first register logs in');
    is(scalar @{$ua->{requests}}, 2, 'token and config');

    ($p, $ua) = processor(keep_cache => 1, responses => [ $config_ok->() ]);
    is($p->register, '', 'second register reuses the token');
    is(scalar @{$ua->{requests}}, 1, 'no login with a cached token');
    check_signed($ua->{requests}[0], 'device/config/xml', 'cached token config');

    ($p, $ua) = processor(keep_cache => 1, params => { serial_number => 'SN123' },
        responses => [ json_res({ retCode => 0, msg => '', data => { total => 1, success => 1, failure => 0, errorMacList => [] } }) ]);
    is($p->unregister, '', 'unregister reuses the token');
    is(scalar @{$ua->{requests}}, 1, 'only the delete request');
    $ua->{queue} = [];

    ($p, $ua) = processor(keep_cache => 1, redirect_params => { client_secret => 'other' },
        responses => [ json_res({ access_token => 'tok-3', expires_in => 3600 }), $config_ok->() ]);
    is($p->register, '', 'changed credentials log in again');
    is($ua->{requests}[0]->uri, 'https://eu.gdms.cloud/oapi/oauth/token', 'new login with changed credentials');
}
{
    my ($p, $ua) = processor(responses => [
        json_res({ access_token => 'tok-1', expires_in => 100 }), $config_ok->() ]);
    is($p->register, '', 'register with a short lived token');
    ($p, $ua) = processor(keep_cache => 1, responses => [ $token_res, $config_ok->() ]);
    is($p->register, '', 'register after the token is about to expire');
    is(scalar @{$ua->{requests}}, 2, 'token about to expire is not reused');
}
foreach my $refused (
        [ 'HTTP 401', json_res({ error => 'invalid_token', error_description => 'Invalid access token' }, 401) ],
        [ 'retCode 401', json_res({ retCode => 401, msg => 'token missing' }) ]) {
    my ($p, $ua) = processor(responses => [ $token_res, $config_ok->() ]);
    $p->register;
    ($p, $ua) = processor(keep_cache => 1, responses => [
        $refused->[1],
        json_res({ access_token => 'tok-2', expires_in => 86400 }),
        $config_ok->(),
    ]);
    is($p->register, '', "cached token refused ($refused->[0]): login again and retry");
    my @r = @{$ua->{requests}};
    is(scalar @r, 3, "$refused->[0]: config, token, config");
    is($r[1]->uri, 'https://eu.gdms.cloud/oapi/oauth/token', "$refused->[0]: new login");
    check_signed($r[2], 'device/config/xml', "$refused->[0]: retried config", 'tok-2');

    ($p, $ua) = processor(keep_cache => 1, responses => [ $config_ok->() ]);
    is($p->register, '', "$refused->[0]: new token cached");
    check_signed($ua->{requests}[0], 'device/config/xml', "$refused->[0]: cached new token", 'tok-2');
}
{
    my ($p, $ua) = processor(responses => [
        $token_res, json_res({ error => 'invalid_token', error_description => 'Invalid access token' }, 401) ]);
    is($p->register, 'GDMS push config failed: Invalid access token',
        'fresh token refused: no retry loop');
    is(scalar @{$ua->{requests}}, 2, 'fresh token is not retried');
}

{
    my ($p, $ua) = processor(params => { serial_number => 'SN123' },
        responses => [ $token_res, json_res({ retCode => 0, msg => '', data => '' }) ]);
    is($p->unregister, '', 'delete with an unexpected data shape does not die');
}

# which changes of a field device register it again
use_ok('NGCP::Panel::Utils::DeviceBootstrap');
{
    package Mock::Obj;
    our $AUTOLOAD;
    sub new { my ($class, %fields) = @_; return bless { %fields }, $class }
    sub AUTOLOAD {
        my ($self) = @_;
        (my $name = $AUTOLOAD) =~ s/.*:://;
        return if $name eq 'DESTROY';
        return $self->{$name};
    }
}
{
    my @calls;
    no warnings qw(redefine once);
    local *NGCP::Panel::Utils::DeviceBootstrap::dispatch = sub {
        my ($c, $action, $fdev, $old_mac, $old_sn) = @_;
        push @calls, [ $action, $old_mac, $old_sn ];
        return 'dispatch error';
    };
    foreach my $case (
            # name, method, mac, sn, old mac, old sn, registered
            [ 'GDMS mac changed', 'redirect_grandstream_gdms', 'b', 'SN', 'a', 'SN', 1 ],
            [ 'GDMS serial number added', 'redirect_grandstream_gdms', 'a', 'SN', 'a', undef, 1 ],
            [ 'GDMS serial number changed', 'redirect_grandstream_gdms', 'a', 'SN2', 'a', 'SN', 1 ],
            [ 'GDMS serial number cleared', 'redirect_grandstream_gdms', 'a', undef, 'a', 'SN', 1 ],
            [ 'GDMS unchanged', 'redirect_grandstream_gdms', 'a', 'SN', 'a', 'SN', 0 ],
            [ 'GAPS mac changed', 'redirect_grandstream', 'b', undef, 'a', undef, 1 ],
            [ 'GAPS serial number added', 'redirect_grandstream', 'a', 'SN', 'a', undef, 0 ],
            [ 'Yealink serial number changed', 'redirect_yealink', 'a', 'SN2', 'a', 'SN', 0 ]) {
        my ($name, $method, $mac, $sn, $old_mac, $old_sn, $registered) = @$case;
        my $fdev = Mock::Obj->new(identifier => $mac, serial_number => $sn,
            profile => Mock::Obj->new(config => Mock::Obj->new(
                device => Mock::Obj->new(bootstrap_method => $method))));
        @calls = ();
        my $err = NGCP::Panel::Utils::DeviceBootstrap::register_on_change(
            Mock::C->new, $fdev, $old_mac, $old_sn);
        if ($registered) {
            is_deeply(\@calls, [ [ 'register', $old_mac, $old_sn ] ], "$name: registered");
            is($err, 'dispatch error', "$name: error returned");
        } else {
            is(scalar @calls, 0, "$name: not registered");
            ok(!$err, "$name: no error");
        }
    }
}

is(NGCP::Panel::Utils::DeviceBootstrap::GrandstreamGDMS->new(params => {})->register_model, '',
    'register_model is a no-op');
is(NGCP::Panel::Utils::DeviceBootstrap::GrandstreamGDMS->new(params => {})->ssl_vendor_key,
    'grandstream_gdms', 'own ssl skip key');

done_testing;
