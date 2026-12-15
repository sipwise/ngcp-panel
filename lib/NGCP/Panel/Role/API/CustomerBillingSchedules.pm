package NGCP::Panel::Role::API::CustomerBillingSchedules;
use NGCP::Panel::Utils::Generic qw(:all);

use Sipwise::Base;

use parent 'NGCP::Panel::Role::API';

use Data::HAL::Link qw();
use HTTP::Status qw(:constants);
use JSON::Types;
use NGCP::Panel::Utils::Contract;
use NGCP::Panel::Utils::DateTime;
use NGCP::Panel::Utils::BillingMappings qw();

sub _item_rs {
    my ($self, $c) = @_;

    # filtered based on role
    return NGCP::Panel::Utils::Contract::get_customer_rs(
        c => $c,
        include_terminated => 1,
    );
}

sub get_form {
    my ($self, $c) = @_;
    return '';
}

# validate parameters before processing any item of the collection
sub get_list {
    my ($self, $c) = @_;
    my ($valid) = $self->get_now($c);
    return unless $valid;
    return $self->item_rs($c);
}

sub get_now {
    my ($self, $c) = @_;

    return (1, undef) unless exists $c->req->query_params->{now};

    my $now = eval { NGCP::Panel::Utils::DateTime::from_string($c->req->query_params->{now}); };
    unless ($now) {
        $self->error($c, HTTP_UNPROCESSABLE_ENTITY, "Invalid datetime format in query parameter 'now'.");
        return (0, undef);
    }
    return (1, $now);
}

sub hal_links {
    my ($self, $c, $item, $resource, $form) = @_;
    return [
        Data::HAL::Link->new(relation => 'ngcp:customers', href => sprintf("/api/customers/%d", $item->id)),
    ];
}

sub resource_from_item {
    my ($self, $c, $item) = @_;

    my ($valid, $now) = $self->get_now($c);
    return unless $valid;

    # same structure as returned by the panel's /customer/<id>/billingmappings/ajax.
    # The empty range prevents reading one from the request body, all intervals are returned.
    my $events = NGCP::Panel::Utils::BillingMappings::get_billingmappings_timeline_data($c, $item, {});

    # the intervals in effect cannot be derived from the events alone, as an
    # older interval gets effective again when a newer one ends.
    my %in_effect = map { $_ => 1 } @{ NGCP::Panel::Utils::BillingMappings::get_effective_billing_mapping_ids(
        c => $c,
        contract => $item,
        now => $now,
    ) };
    $_->{in_effect} = JSON::Types::bool($in_effect{$_->{id}}) foreach @$events;

    return {
        timeline_data => {
            contract => { $item->get_columns },
            events => $events,
        },
    };
}

1;
# vim: set tabstop=4 expandtab:
