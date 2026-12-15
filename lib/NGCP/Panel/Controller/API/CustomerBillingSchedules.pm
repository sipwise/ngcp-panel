package NGCP::Panel::Controller::API::CustomerBillingSchedules;
use NGCP::Panel::Utils::Generic qw(:all);

use Sipwise::Base;

use HTTP::Status qw(:constants);

sub allowed_methods{
    return [qw/GET OPTIONS HEAD/];
}

sub api_description {
    return 'Returns for each customer the complete billing profile schedule (past, current and future <a href="#billingprofiles">Billing Profile</a> / <a href="#billingnetworks">Billing Network</a> intervals, including names) as required to render a timeline. Intervals in effect at the time of the request (or the one given by the "now" query parameter) are flagged by "in_effect"; these can be multiple if billing networks are used.';
};

sub query_params {
    return [
        {
            param => 'reseller_id',
            description => 'Filter for customers belonging to a specific reseller',
            query => {
                first => sub {
                    my $q = shift;
                    { 'contact.reseller_id' => $q };
                },
                second => sub { }, # contact is already joined
            },
        },
        {
            param => 'now',
            description => 'The point in time (YYYY-MM-DDThh:mm:ss, optionally followed by Z for UTC) to determine the "in_effect" flag for, instead of the current time. Also supported when fetching a single item.',
        },
    ];
}

use parent qw/NGCP::Panel::Role::Entities NGCP::Panel::Role::API::CustomerBillingSchedules/;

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
