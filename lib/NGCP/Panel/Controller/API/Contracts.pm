package NGCP::Panel::Controller::API::Contracts;
use NGCP::Panel::Utils::Generic qw(:all);

use Sipwise::Base;

use boolean qw(true);
use Data::HAL qw();
use Data::HAL::Link qw();
use HTTP::Headers qw();
use HTTP::Status qw(:constants);

use NGCP::Panel::Utils::DateTime;
use NGCP::Panel::Utils::Contract;
use NGCP::Panel::Utils::ProfilePackages qw();
use NGCP::Panel::Utils::BillingMappings qw();

sub allowed_methods{
    return [qw/GET POST OPTIONS HEAD/];
}

sub api_description {
    return 'Defines a billing container for peerings and resellers. A <a href="#billingprofiles">Billing Profile</a> is assigned to a contract, and it has <a href="#contractbalances">Contract Balances</a> indicating the saldo of the contract for current and past billing intervals. The "contact_id" and "billing_profile_id" fields can be resolved into the referenced resources via "?expand=contact_id,billing_profile_id".';
};

sub query_params {
    return [
        {
            param => 'contact_id',
            description => 'Filter for contracts with a specific contact id',
            query => {
                first => sub {
                    my $q = shift;
                    { contact_id => $q };
                },
                second => sub {},
            },
        },
        {
            param => 'status',
            description => 'Filter for contracts with a specific status (comma-separated list of statuses to include possible)',
            query => {
                first => sub {
                    my $q = shift;
                    my @l = split /,/, $q;
                    { 'me.status' => { -in => \@l }};
                },
                second => sub {},
            },
        },
        {
            param => 'not_status',
            description => 'Filter for contracts not having a specific status (comma-separated list of statuses to exclude possible)',
            query => {
                first => sub {
                    my $q = shift;
                    my @l = split /,/, $q;
                    { 'me.status' => { -not_in => \@l }};
                },
                second => sub {},
            },
        },
        {
            param => 'external_id',
            description => 'Filter for contracts with a specific external id',
            query_type => 'wildcard',
        },
        {
            param => 'type',
            description => 'Filter for contracts with a specific type',
            query => {
                first => sub {
                    my ($q,$c) = @_;
                    my @product_ids = map { $_->id; } $c->model('DB')->resultset('products')->search_rs({ 'class' => [split(/\s*[,;]\s*/,$q)] })->all;
                    { 'product_id' => { -in => [ @product_ids ] }, };
                },
                second => sub {},
            },
        },
        {
            param => 'reseller_assigned',
            description => 'Filter for contracts that are (1) or are not (0) used by a reseller',
            query => {
                first => sub {
                    my ($q,$c) = @_;
                    my $except = $c->req->query_params->{reseller_assigned_except};
                    my $used_rs = $c->model('DB')->resultset('resellers')->search_rs(
                        is_int($except) ? { 'me.id' => { '!=' => $except } } : {},
                    );
                    my $used = $used_rs->get_column('contract_id')->as_query;
                    { 'me.id' => { (is_true($q) ? '-in' : '-not_in') => $used } };
                },
                second => sub {},
            },
        },
        {
            param => 'reseller_assigned_except',
            description => 'Used together with reseller_assigned: the contract of the reseller with this id is treated as not used by a reseller (e.g. to keep the current contract when editing a reseller)',
        },
        {
            param => 'contact_email',
            description => 'Filter for contracts whose contact has a specific email address',
            query => {
                first => sub {
                    my $q = shift;
                    return { 'contact.email' => $q } if !defined $q || ref $q;
                    my ($pattern,$is_pattern) = escape_search_string_pattern($q);
                    { 'contact.email' => { like => $pattern } };
                },
                second => sub {
                    return { join => 'contact' };
                },
            },
        },
        {
            param => 'billing_profile_name',
            description => 'Filter for contracts whose currently active billing profile has a specific name',
            query => {
                first => sub {
                    my $q = shift;
                    return { 'billing_profile.name' => $q } if !defined $q || ref $q;
                    my ($pattern,$is_pattern) = escape_search_string_pattern($q);
                    { 'billing_profile.name' => { like => $pattern } };
                },
                second => sub {
                    return { join => { actual_billing_profile => 'billing_profile' } };
                },
            },
        },
    ];
}

sub order_by_cols {
    return
        {
            contact_email => 'contact.email',
            billing_profile_name => 'billing_profile.name',
        },
        {
            columns_are_additional => 1,
            contact_email => {
                join => 'contact',
            },
            billing_profile_name => {
                join => { actual_billing_profile => 'billing_profile' },
            },
        };
}

use parent qw/NGCP::Panel::Role::Entities NGCP::Panel::Role::API::Contracts/;

sub resource_name{
    return 'contracts';
}

sub dispatch_path{
    return '/api/contracts/';
}

sub relation{
    return 'http://purl.org/sipwise/ngcp-api/#rel-contracts';
}

__PACKAGE__->set_config({
    allowed_roles => [qw/admin/],
});

sub GET :Allow {
    my ($self, $c) = @_;
    my $page = $c->request->params->{page} // 1;
    my $rows = $c->request->params->{rows} // 10;
    $c->model('DB')->set_transaction_isolation('READ COMMITTED');
    my $guard = $c->model('DB')->txn_scope_guard;
    {
        my $now = NGCP::Panel::Utils::DateTime::current_local;
        my $include_terminated =
            defined $c->request->query_params->{status}
            || defined $c->request->query_params->{not_status};
        my $contracts_rs = $self->item_rs($c, $include_terminated ? 1 : 0, $now);
        (my $total_count, $contracts_rs, my $contracts_rows) = $self->paginate_order_collection($c, $contracts_rs);

        my $contracts;
        if ($c->config->{api}{underrun_lock_on_request}) {
            $contracts = NGCP::Panel::Utils::Contract::acquire_contract_rowlocks(
                c => $c,
                rs => $contracts_rs,
                contract_id_field => 'id',
                skip_locked => ($c->request->header('X-Delay-Commit') ? 0 : 1),
            );
        } else {
            $contracts = [$contracts_rs->all];
        }

        my (@embedded, @links);
        my $form = $self->get_form($c);
        $self->expand_prepare_collection($c);
        for my $contract (@$contracts) {
            #NGCP::Panel::Utils::ProfilePackages::get_contract_balance
            push @embedded, $self->hal_from_item($c, $contract, $form, { now => $now });
            push @links, Data::HAL::Link->new(
                relation => 'ngcp:'.$self->resource_name,
                href     => sprintf('/%s%d', $c->request->path, $contract->id),
            );
        }
        $self->expand_collection_fields($c, \@embedded);

        if ($c->config->{api}{underrun_lock_on_request}) {
            $self->delay_commit($c,$guard); #potential db write ops in hal_from
        }

        push @links,
            Data::HAL::Link->new(
                relation => 'curies',
                href => 'http://purl.org/sipwise/ngcp-api/#rel-{rel}',
                name => 'ngcp',
                templated => true,
            ),
            Data::HAL::Link->new(relation => 'profile', href => 'http://purl.org/sipwise/ngcp-api/'),
            $self->collection_nav_links($c, $page, $rows, $total_count, $c->request->path, $c->request->query_params);

        my $hal = Data::HAL->new(
            embedded => [@embedded],
            links => [@links],
        );
        $hal->resource({
            total_count => $total_count,
        });
        my $response = HTTP::Response->new(HTTP_OK, undef,
            HTTP::Headers->new($hal->http_headers(skip_links => 1)), $hal->as_json);
        $c->response->headers($response->headers);
        $c->response->body($response->content);
        return;
    }
    return;
}

sub create_item {
    my ($self, $c, $resource, $form, $process_extras) = @_;
    my $schema = $c->model('DB');

    my $syscontact = $schema->resultset('contacts')
        ->search({
            'me.status' => { '!=' => 'terminated' },
        })->find($resource->{contact_id});

    unless($syscontact) {
        $self->error($c, HTTP_UNPROCESSABLE_ENTITY, "Invalid 'contact_id'");
        return;
    }

    my $mappings_to_create = [];
    last unless NGCP::Panel::Utils::BillingMappings::prepare_billing_mappings(
        c => $c,
        resource => $resource,
        old_resource => undef,
        mappings_to_create => $mappings_to_create,
        err_code => sub {
            my ($err) = @_;
            $self->error($c, HTTP_UNPROCESSABLE_ENTITY, $err);
        });

    my $product_class = delete $resource->{type};
    my $product = $schema->resultset('products')->search_rs({ class => $product_class })->first;
    unless($product) {
        $self->error($c, HTTP_UNPROCESSABLE_ENTITY, "Invalid 'type'.");
        return;
    }
    $resource->{product_id} = $product->id;
    if (
        NGCP::Panel::Utils::Contract::is_peering_reseller_product( c => $c, product => $product )
        &&
        ( my $prepaid_billing_profile_exist = NGCP::Panel::Utils::BillingMappings::check_prepaid_profiles_exist(
            c => $c,
            mappings_to_create => $mappings_to_create) )
    ) {
        $self->error($c, HTTP_UNPROCESSABLE_ENTITY, "Peering/reseller contract can't be connected to the prepaid billing profile $prepaid_billing_profile_exist.");
        return;
    }

    if (NGCP::Panel::Utils::Contract::is_peering_product(
        c => $c, product => $product) && defined $resource->{max_subscribers}) {
        $self->error($c, HTTP_UNPROCESSABLE_ENTITY, "Peering contract should not have 'max_subscribers' defined.");
        return;
    }

    my $now = NGCP::Panel::Utils::DateTime::current_local;
    $resource->{create_timestamp} = $now;
    $resource->{modify_timestamp} = $now;
    my $contract;

    try {
        $contract = $schema->resultset('contracts')->create($resource);
    } catch($e) {
        $self->error($c, HTTP_INTERNAL_SERVER_ERROR, "Failed to create contract.", $e);
        return;
    }

    if($contract->contact->reseller_id) {
        $self->error($c, HTTP_UNPROCESSABLE_ENTITY, "The contact_id is not a valid ngcp:systemcontacts item, but an ngcp:customercontacts item");
        return;
    }

    try {
        NGCP::Panel::Utils::BillingMappings::append_billing_mappings(c => $c,
            contract => $contract,
            mappings_to_create => $mappings_to_create,
        );

        $contract = $self->contract_by_id($c, $contract->id,1,$now);
        NGCP::Panel::Utils::ProfilePackages::create_initial_contract_balances(c => $c,
            contract => $contract,
        );
    } catch($e) {
        $self->error($c, HTTP_INTERNAL_SERVER_ERROR, "Failed to create contract.", $e);
        return;
    }

    return $contract;
}

1;

# vim: set tabstop=4 expandtab:
