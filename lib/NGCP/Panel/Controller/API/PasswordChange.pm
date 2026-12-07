package NGCP::Panel::Controller::API::PasswordChange;
use NGCP::Panel::Utils::Generic qw(:all);

use Sipwise::Base;

use boolean qw(true);
use Data::HAL qw();
use Data::HAL::Link qw();
use HTTP::Headers qw();
use HTTP::Status qw(:constants);
use JSON qw();

use NGCP::Panel::Utils::Auth;
use NGCP::Panel::Utils::Admin;
use NGCP::Panel::Utils::Subscriber;

sub allowed_methods{
    return [qw/POST OPTIONS/];
}

use parent qw/NGCP::Panel::Role::Entities NGCP::Panel::Role::API::PasswordChange/;

sub api_description {
    return 'Change password of a user. Authenticated requests change the password of the authenticated user and only need <b>new_password</b>. Requests without credentials in the Authorization header (e.g. if the password has expired) must provide <b>username</b>, the current <b>password</b> and, if 2FA is enabled, <b>otp</b> along with <b>new_password</b>.';
}

sub query_params {
    return [
    ];
}

sub resource_name{
    return 'passwordchange';
}

sub dispatch_path{
    return '/api/passwordchange/';
}

sub relation{
    return 'http://purl.org/sipwise/ngcp-api/#rel-passwordchange';
}

__PACKAGE__->set_config({
    action => {
        map { $_ => {
            Args => 0,
            Does => [qw(CheckTrailingSlash RequireSSL)],
            Method => $_,
            Path => __PACKAGE__->dispatch_path,
        } } @{ __PACKAGE__->allowed_methods },
    },
});

sub auto :Private {
    my ($self, $c) = @_;

    return unless $self->SUPER::auto($c);

    # authenticated requests passed Root::auto already
    return 1 if $c->user_exists;

    # unauthenticated request: credentials are provided in the body
    return 1 if $c->req->method ne 'POST';

    my $data = eval { JSON::from_json($c->stash->{body} // '', { utf8 => 1 }) };
    unless (ref $data eq 'HASH') {
        $self->error($c, HTTP_BAD_REQUEST, "Failed to parse body as JSON object.");
        return;
    }

    my $user = $data->{username} // '';
    my $pass = $data->{password} // '';
    unless (length $user && length $pass) {
        $self->error($c, HTTP_UNPROCESSABLE_ENTITY,
            "Fields 'username' and 'password' are required for unauthenticated requests.");
        return;
    }

    my $ngcp_realm = $c->request->env->{NGCP_REALM} // 'admin';
    my $res = NGCP::Panel::Utils::Auth::authenticate_credentials(
        c => $c,
        realm => $ngcp_realm,
        user => $user,
        pass => $pass,
        otp => $data->{otp},
        api => 1,
        check_domain => 1,
    );

    if ($res && $res == -2) {
        $self->error($c, HTTP_FORBIDDEN, "Banned");
        return;
    } elsif ($res && $res == -3) {
        $self->error($c, HTTP_FORBIDDEN, "Invalid OTP");
        return;
    } elsif (!$res || !$c->user_exists) {
        $c->log->warn("invalid password change login from '"
            . $c->qs($c->req->address) . "' by '" . $c->qs($user) . "'");
        $self->error($c, HTTP_FORBIDDEN, "Invalid username or password");
        return;
    }

    if ($c->user->can('is_active') && !$c->user->is_active) {
        $c->user->logout;
        $self->error($c, HTTP_FORBIDDEN, "Invalid username or password");
        return;
    }

    $c->stash->{password_change_old_password} = $pass;

    return 1;
}

sub return_representation_post {}

sub create_item {
    my ($self, $c, $resource, $form, $process_extras) = @_;

    my $item = $c->user;

    my $new_password = $resource->{new_password} // '';
    if (defined $c->stash->{password_change_old_password}
        && $new_password eq $c->stash->{password_change_old_password}) {
        $self->error($c, HTTP_UNPROCESSABLE_ENTITY,
            "Password must not be equal to the old password.");
        return;
    }

    try {
        my $ngcp_realm = $c->request->env->{NGCP_REALM} // 'admin';
        if ($ngcp_realm eq 'admin') {
            $item->update({
                saltedpass => NGCP::Panel::Utils::Auth::generate_salted_hash($new_password),
            });
            NGCP::Panel::Utils::Admin::insert_password_journal(
                $c, $item, $new_password
            );
        } elsif ($ngcp_realm eq 'subscriber') {
            $item->update({
                webpassword => $NGCP::Panel::Utils::Auth::ENCRYPT_SUBSCRIBER_WEBPASSWORDS
                                ? NGCP::Panel::Utils::Auth::generate_salted_hash($new_password)
                                : $new_password,
            });
            NGCP::Panel::Utils::Subscriber::insert_webpassword_journal(
                $c, $item, $new_password
            );
        }
    } catch ($e) {
        $self->error($c, HTTP_INTERNAL_SERVER_ERROR, "Failed to change password.", $e);
        return;
    }

    $c->response->status(HTTP_NO_CONTENT);
    $c->response->body(q());

    return $item;
}

1;

# vim: set tabstop=4 expandtab:
