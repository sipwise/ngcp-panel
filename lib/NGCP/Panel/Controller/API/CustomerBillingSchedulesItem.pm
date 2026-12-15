package NGCP::Panel::Controller::API::CustomerBillingSchedulesItem;
use NGCP::Panel::Utils::Generic qw(:all);

use Sipwise::Base;

use HTTP::Status qw(:constants);
require Catalyst::ActionRole::ACL;
require NGCP::Panel::Role::HTTPMethods;
require Catalyst::ActionRole::RequireSSL;

sub allowed_methods{
    return [qw/GET OPTIONS HEAD/];
}

use parent qw/NGCP::Panel::Role::EntitiesItem NGCP::Panel::Role::API::CustomerBillingSchedules/;

sub resource_name{
    return 'customerbillingschedules';
}

sub dispatch_path{
    return '/api/customerbillingschedules/';
}

sub relation{
    return 'http://purl.org/sipwise/ngcp-api/#rel-customerbillingschedules';
}

__PACKAGE__->set_config({
    allowed_roles => [qw/admin reseller ccareadmin ccare/],
});

1;

# vim: set tabstop=4 expandtab:
