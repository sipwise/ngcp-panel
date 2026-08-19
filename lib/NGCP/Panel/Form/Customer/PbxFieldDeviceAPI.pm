package NGCP::Panel::Form::Customer::PbxFieldDeviceAPI;

use HTML::FormHandler::Moose;
extends 'HTML::FormHandler';

use HTML::FormHandler::Widget::Block::Bootstrap;

has_field 'customer' => (
    type => '+NGCP::Panel::Field::CustomerContract',
    label => 'Customer',
    validate_when_empty => 1,
    element_attr => {
        rel => ['tooltip'],
        title => ['The customer contract this device is belonging to.']
    },
);

has_field 'profile_id' => (
    type => '+NGCP::Panel::Field::PosInteger',
    required => 1,
    label => 'Device Profile',
    element_attr => {
        rel => ['tooltip'],
        title => ['The id of the device profile this device is provisioned from.'],
        expand => {
            class => 'NGCP::Panel::Role::API::PbxDeviceProfiles',
            allowed_roles => [qw(admin reseller subscriberadmin)],
        },
    },
);

has_field 'identifier' => (
    type => 'Text',
    required => 1,
    label => 'MAC Address / Identifier',
    element_attr => {
        rel => ['tooltip'],
        title => ['The MAC address, or other unique identifier, the device uses to fetch its provisioning configuration.'],
    },
);

has_field 'station_name' => (
    type => 'Text',
    required => 1,
    label => 'Station Name',
    element_attr => {
        rel => ['tooltip'],
        title => ['A human readable name identifying this device within the customer.'],
    },
);

has_field 'serial_number' => (
    type => 'Text',
    required => 0,
    maxlength => 64,
    label => 'Serial Number',
    element_attr => {
        rel => ['tooltip'],
        title => ['The serial number (S/N) of the device. Optional, used by Grandstream GDMS to add the device to the GDMS account.']
    },
);

has_field 'lines' => (
    type => 'Repeatable',
    label => 'Lines/Keys',
    setup_for_js => 1,
    do_wrapper => 1,
    do_label => 1,
    required => 0,
    validate_when_empty => 1,
    tags => {
        controls_div => 1,
    },
    wrapper_class => [qw/hfh-rep-block/],
    element_attr => {
        rel => ['tooltip'],
        title => ["The lines for this pbx device. Required keys are 'linerange' (name of range to use), 'key_num' (key number in line range, starting from 0), 'type' (one of 'private', 'shared', 'blf', 'speeddial', 'forward', 'transfer'), 'subscriber_id' (the subscriber mapped to this key)."],
    },
);

has_field 'lines.linerange' => (
    type => 'Text',
    required => 1,
    label => 'Linerange',
    element_attr => {
        rel => ['tooltip'],
        title => ['The linerange name to use.'],
    },
);

has_field 'lines.subscriber_id' => (
    type => '+NGCP::Panel::Field::PosInteger',
    required => 1,
    label => 'Subscriber',
    element_attr => {
        rel => ['tooltip'],
        title => ['The subscriber to use on this line/key'],
    },
);

has_field 'lines.key_num' => (
    type => '+NGCP::Panel::Field::PosInteger',
    required => 1,
    label => 'Line/Key Number (starting from 0)',
    element_attr => {
        rel => ['tooltip'],
        title => ['The line/key to use (starting from 0)'],
    },
);

has_field 'lines.type' => (
    type => 'Select',
    required => 1,
    label => 'Line/Key Type',
    options => [
        { label => "private", value => "private" },
        { label => "shared", value => "shared" },
        { label => "blf", value => "blf" },
        { label => "speeddial", value => "speeddial" },
        { label => "forward", value => "forward" },
        { label => "transfer", value => "transfer" },
    ],
    element_attr => {
        rel => ['tooltip'],
        title => ['The type of feature to use on this line/key'],
    },
    element_class => [qw/ngcp-linetype-select/],
);

has_field 'lines.target_number' => (
    type => 'Text',
    required => 0,
    label => 'Linerange',
    element_attr => {
        rel => ['tooltip'],
        title => ['The target number.'],
    },
);

has_field 'lines.label' => (
    type => 'Text',
    required => 0,
    label => 'Linelabel',
    element_attr => {
        rel => ['tooltip'],
        title => ['The key label'],
    },
);

has_field 'lines.deviceid_number_id' => (
    type => '+NGCP::Panel::Field::PosInteger',
    required => 0,
    label => 'Device id',
    element_attr => {
        rel => ['tooltip'],
        title => ['The number id (which must be marked as device id) used for this line/subscriber assignment.'],
    },
);

1;
# vim: set tabstop=4 expandtab:
