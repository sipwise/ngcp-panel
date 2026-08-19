package NGCP::Panel::Form::PasswordChangeAPI;

use HTML::FormHandler::Moose;
use Email::Valid;
use NGCP::Panel::Utils::Form;
extends 'HTML::FormHandler';

has_field 'username' => (
    type => 'Text',
    required => 0,
    label => 'Username',
    element_attr => {
        rel => ['tooltip'],
        title => ['Login name of the user, only for unauthenticated requests.'],
    },
);

has_field 'password' => (
    type => 'Password',
    required => 0,
    label => 'Current password',
    element_attr => {
        rel => ['tooltip'],
        title => ['Current password of the user, only for unauthenticated requests.'],
    },
);

has_field 'otp' => (
    type => 'Text',
    required => 0,
    label => 'One-time code',
    element_attr => {
        rel => ['tooltip'],
        title => ['One-time code if 2FA is enabled, only for unauthenticated requests.'],
    },
);

has_field 'new_password' => (
    type => 'Password',
    required => 1,
    label => 'Password',
    element_attr => {
        rel => ['tooltip'],
        title => ['The new password to set for the authenticated user. Must satisfy the configured password policy.'],
    },
);

has_block 'fields' => (
    tag => 'div',
    class => [qw/modal-body/],
    render_list => [qw/username password otp new_password/],
);

sub validate_new_password {
    my ($self, $field) = @_;
    my $c = $self->form->ctx;
    return unless $c;

    NGCP::Panel::Utils::Form::validate_password(c => $c, field => $field, utf8 => 0, password_change => 1);
}

1;
# vim: set tabstop=4 expandtab:
