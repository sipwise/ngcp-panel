package NGCP::Panel::Form::Administrator::APICert;
use HTML::FormHandler::Moose;
extends 'HTML::FormHandler';

has_field 'login' => (
    type => 'Text',
    required => 0,
    minlength => 5,
    element_attr => {
        rel => ['tooltip'],
        title => ['The login of the administrator to issue the certificate for. Defaults to the authenticated administrator, and is forced to it for read-only administrators.'],
    },
);

1;

# vim: set tabstop=4 expandtab:
