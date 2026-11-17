package NGCP::Panel::Form::Device::Model;

use HTML::FormHandler::Moose;
extends 'HTML::FormHandler';

use HTML::FormHandler::Widget::Block::Bootstrap;

with 'NGCP::Panel::Render::RepeatableJs';

has '+widget_wrapper' => ( default => 'Bootstrap' );
has '+enctype' => ( default => 'multipart/form-data');
has_field 'submitid' => ( type => 'Hidden' );
sub build_render_list {[qw/submitid fields actions/]}
sub build_form_element_class {[qw(form-horizontal)]}

has_field 'vendor' => (
    type => 'Text',
    required => 1,
    label => 'Vendor',
    element_attr => {
        rel => ['tooltip'],
        title => ['The vendor name of this device.'],
        javascript => ' onchange="vendor2bootstrapMethod(this);" ',
    },
);
has_field 'type' => (
    type => 'Select',
    required => 1,
    label => 'Model type',
    options => [
        { label => 'Phone device', value => 'phone' },
        { label => 'Extension device', value => 'extension' },
    ],
    default => 'phone',
    element_attr => {
        rel => ['tooltip'],
        title => ['Phone or the phone extension'],
        javascript => ' onchange="typeDynamicFields(this.options[this.selectedIndex].value);" ',
    },
);
has_field 'extensions_num' => (
    type => 'Integer',
    label => 'Number of extension modules',
    default => '0',
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone/],
    element_attr => {
        rel => ['tooltip'],
        title => ['The max number of extension modules which can be attached to this device model.'],
    },
);

has_field 'model' => (
    type => 'Text',
    required => 1,
    label => 'Model',
    element_attr => {
        rel => ['tooltip'],
        title => ['The model name of this device.'],
    },
);

has_field 'front_image' => (
    type => 'Upload',
    required => 1,
    label => 'Front Image',
    max_size => '67108864', # 64MB
);

has_field 'front_thumbnail' => (
    type => 'Upload',
    required => 0,
    label => 'Front Image Thumbnail',
    max_size => '67108864', # 64MB
);

has_field 'mac_image' => (
    type => 'Upload',
    required => 0,
    label => 'MAC Address Image',
    max_size => '67108864', # 64MB
);

has_field 'connectable_models' => (
    type => '+NGCP::Panel::Field::DataTable',
    label => 'Connectable Models',
    do_label => 0,
    do_wrapper => 1,
    required => 0,
    wrapper_class => [qw/ngcp-devicetype  ngcp-devicetype-phone/],
    template => 'helpers/datatables_multifield.tt',
    ajax_src => '/device/extensionmodel/ajax',
    table_titles => ['#',  'Type', 'Vendor', 'Model'],
    table_fields => ['id', 'type', 'vendor', 'model'],
    element_attr => {
        rel => ['tooltip'],
        title => ['The extension modules which can be attached to this device model.'],
    },
);


has_field 'linerange' => (
    type => 'Repeatable',
    label => 'Line/Key Range',
    setup_for_js => 1,
    do_wrapper => 1,
    do_label => 1,
    required => 1,
    tags => {
        controls_div => 1,
    },
    wrapper_class => [qw/hfh-rep-block/],
    element_attr => {
        rel => ['tooltip'],
        title => ['An array of line/key definitions for this device. Each element is a hash containing the keys name, can_private, can_shared, can_blf, can_speeddial, can_forward, can_transfer and keys (which in turn is an array of hashes having x, y and labelpos allowing top, bottom, left right).'],
    },
);

has_field 'linerange.id' => (
    type => 'Hidden',
);

has_field 'linerange.name' => (
    type => 'Text',
    label => 'Name',
    default => 'Phone Keys',
    element_attr => {
        rel => ['tooltip'],
        title => ['The Name of this range, e.g. Phone Keys or Attendant Console 1 Keys, accessible in the config template array via phone.lineranges[].name'],
    },
);

has_field 'linerange.can_private' => (
    type => 'Boolean',
    label => 'Supports Private Line',
    default => 1,
    element_attr => {
        rel => ['tooltip'],
        title => ['Lines/Keys in this range can be used as regular phone lines. Value is accessible in the config template via phone.lineranges[].lines[].can_private'],
    },
);

has_field 'linerange.can_shared' => (
    type => 'Boolean',
    label => 'Supports Shared Line',
    default => 0,
    element_attr => {
        rel => ['tooltip'],
        title => ['Lines/Keys in this range can be used as shared lines. Value is accessible in the config template via phone.lineranges[].lines[].can_shared'],
    },
);

has_field 'linerange.can_blf' => (
    type => 'Boolean',
    label => 'Supports Busy Lamp Field',
    default => 0,
    element_attr => {
        rel => ['tooltip'],
        title => ['Lines/Keys in this range can be used as Busy Lamp Field. Value is accessible in the config template via phone.lineranges[].lines[].can_blf'],
    },
);

has_field 'linerange.can_speeddial' => (
    type => 'Boolean',
    label => 'Supports Speeddial',
    default => 0,
    element_attr => {
        rel => ['tooltip'],
        title => ['Lines/Keys in this range can be used as speeddial. Value is accessible in the config template via phone.lineranges[].lines[].can_speeddial'],
    },
);

has_field 'linerange.can_forward' => (
    type => 'Boolean',
    label => 'Supports Forward',
    default => 0,
    element_attr => {
        rel => ['tooltip'],
        title => ['Lines/Keys in this range can be used as forward. Value is accessible in the config template via phone.lineranges[].lines[].can_forward'],
    },
);

has_field 'linerange.can_transfer' => (
    type => 'Boolean',
    label => 'Supports Transfer',
    default => 0,
    element_attr => {
        rel => ['tooltip'],
        title => ['Lines/Keys in this range can be used as transfer. Value is accessible in the config template via phone.lineranges[].lines[].can_transfer'],
    },
);

has_field 'linerange.keys' => (
    type => 'Repeatable',
    label => 'Key Definition',
    setup_for_js => 1,
    do_wrapper => 1,
    do_label => 1,
    tags => {
        controls_div => 1,
    },
    wrapper_class => [qw/hfh-nested-rep-block/],
    element_attr => {
        rel => ['tooltip'],
        title => ['The position of the keys on the front image. Attributes are x, y, labelpos (how the label for the key is displayed in the web interface, relative to the given coordinates; one of top, bottom, left, right).'],
    },
);

has_field 'linerange.keys.id' => (
    type => 'Hidden',
);

has_field 'linerange.num_lines' => (
    type => 'Hidden',
    readonly => 1,
);

has_field 'linerange.keys.x' => (
    type => 'PosInteger',
    label => 'x',
    default => 0,
    required => 1,
    element_attr => {
        rel => ['tooltip'],
        title => ['Position of label in frontimage in px from left.'],
    },
);

has_field 'linerange.keys.y' => (
    type => 'PosInteger',
    label => 'y',
    default => 0,
    required => 1,
    element_attr => {
        rel => ['tooltip'],
        title => ['Position of label in frontimage in px from top.'],
    },
);

has_field 'linerange.keys.labelpos' => (
    type => 'Select',
    label => 'Orientation',
    default => 'top',
    required => 1,
    options => [
        { label => 'top', value => 'top' },
        { label => 'topleft', value => 'topleft' },
        { label => 'topright', value => 'topright' },
        { label => 'bottom', value => 'bottom' },
        { label => 'bottomleft', value => 'bottomleft' },
        { label => 'bottomright', value => 'bottomright' },
        { label => 'left', value => 'left' },
        { label => 'right', value => 'right' },
    ],
    element_attr => {
        rel => ['tooltip'],
        title => ['Position of label text relative to label arrow.'],
    },
);

has_field 'linerange.keys.rm' => (
    type => 'RmElement',
    value => 'Remove Key',
    order => 100,
    element_class => [qw/btn btn-primary pull-right/],
);

has_field 'linerange.keys_add' => (
    type => 'AddElement',
    repeatable => 'keys',
    value => 'Add Key',
    element_class => [qw/btn btn-primary pull-right/],
);

has_field 'linerange.rm' => (
    type => 'RmElement',
    value => 'Remove Range',
    order => 100,
    element_class => [qw/btn btn-primary pull-right/],
);

has_field 'linerange_add' => (
    type => 'AddElement',
    repeatable => 'linerange',
    value => 'Add another Line/Key Range',
    element_class => [qw/btn btn-primary pull-right/],
);

has_field 'bootstrap_method' => (
    type => 'Select',
    required => 1,
    label => 'Bootstrap Method',
    wrapper_class => [qw/ngcp-type-phone ngcp-devicetype ngcp-devicetype-phone/],
    options => [
        { label => 'Cisco', value => 'http' },
        { label => 'Panasonic', value => 'redirect_panasonic' },
        { label => 'Yealink', value => 'redirect_yealink' },
        { label => 'Polycom', value => 'redirect_polycom' },
        { label => 'Snom', value => 'redirect_snom' },
        { label => 'Grandstream GAPS (deprecated)', value => 'redirect_grandstream' },
        { label => 'Grandstream GDMS', value => 'redirect_grandstream_gdms' },
        { label => 'ALE', value => 'redirect_ale' },
        { label => 'None', value => 'none' },
    ],
    default => 'http',
    element_attr => {
        rel => ['tooltip'],
        title => ['Method to configure the provisioning server on the phone. One of http, redirect_panasonic, redirect_yealink, redirect_polycom, redirect_snom, redirect_grandstream, redirect_grandstream_gdms, redirect_ale, none.'],
        javascript => ' onchange="bootstrapDynamicFields(this.options[this.selectedIndex].value);" ',
    },
);
has_field 'bootstrap_uri' => (
    type => 'Text',
    required => 0,
    label => 'Bootstrap URI',
    default => '',
    #we don't show this field for polycom, because polycom doesn't support now any possibility to configure provisioning url via API
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone ngcp-bootstrap-config ngcp-bootstrap-config-http ngcp-bootstrap-config-redirect_panasonic ngcp-bootstrap-config-redirect_yealink ngcp-bootstrap-config-redirect_snom ngcp-bootstrap-config-redirect_grandstream ngcp-bootstrap-config-redirect_grandstream_gdms ngcp-bootstrap-config-redirect_ale/],
    element_attr => {
        rel => ['tooltip'],
        title => ['Custom provisioning server URI.'],
    },
);


has_field 'bootstrap_config_http_sync_uri' => (
    type => 'Text',
    required => 0,
    label => 'Bootstrap Sync URI',
    default => 'http://[% client.ip %]/admin/resync',
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone ngcp-bootstrap-config ngcp-bootstrap-config-http/],
    element_attr => {
        rel => ['tooltip'],
        title => ['The sync URI to set the provisioning server of the device (e.g. http://client.ip/admin/resync. The client.ip variable is automatically expanded during provisioning time.'],
    },
);

has_field 'bootstrap_config_http_sync_method' => (
    type => 'Select',
    required => 0,
    label => 'Bootstrap Sync HTTP Method',
    options => [
        { label => 'GET', value => 'GET' },
        { label => 'POST', value => 'POST' },
    ],
    default => 'GET',
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone ngcp-bootstrap-config ngcp-bootstrap-config-http/],
    element_attr => {
        rel => ['tooltip'],
        title => ['The HTTP method to set the provisioning server (one of GET, POST).'],
    },
);

has_field 'bootstrap_config_http_sync_params' => (
    type => 'Text',
    required => 0,
    label => 'Bootstrap Sync Parameters',
    default => '[% server.uri %]/$MA',
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone ngcp-bootstrap-config ngcp-bootstrap-config-http/],
    element_attr => {
        rel => ['tooltip'],
        title => ['The parameters appended to the sync URI when setting the provisioning server, e.g. server.uri/$MA. The server.uri variable is automatically expanded during provisioning time.'],
    },
);
has_field 'bootstrap_config_redirect_panasonic_user' => (
    type => 'Text',
    required => 0,
    label => 'Panasonic username',
    default => '',
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone ngcp-bootstrap-config ngcp-bootstrap-config-redirect_panasonic/],
    element_attr => {
        rel => ['tooltip'],
        title => ['Username used to configure bootstrap url on Panasonic redirect server. Obtained from Panasonic.'],
    },
);
has_field 'bootstrap_config_redirect_panasonic_password' => (
    type => 'Text',
    required => 0,
    label => 'Panasonic password',
    default => '',
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone ngcp-bootstrap-config ngcp-bootstrap-config-redirect_panasonic/],
    element_attr => {
        rel => ['tooltip'],
        title => ['Password used to configure bootstrap url on Panasonic redirect server. Obtained from Panasonic.'],
    },
);
has_field 'bootstrap_config_redirect_yealink_user' => (
    type => 'Text',
    required => 0,
    label => 'Yealink username',
    default => '',
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone ngcp-bootstrap-config ngcp-bootstrap-config-redirect_yealink/],
    element_attr => {
        rel => ['tooltip'],
        title => ['Username used to configure bootstrap url on Yealink redirect server. Obtained from Yealink.'],
    },
);
has_field 'bootstrap_config_redirect_yealink_password' => (
    type => 'Text',
    required => 0,
    label => 'Yealink password',
    default => '',
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone ngcp-bootstrap-config ngcp-bootstrap-config-redirect_yealink/],
    element_attr => {
        rel => ['tooltip'],
        title => ['Password used to configure bootstrap url on Yealink redirect server. Obtained from Yealink.'],
    },
);
has_field 'bootstrap_config_redirect_polycom_user' => (
    type => 'Text',
    required => 0,
    label => 'Polycom username',
    default => '',
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone ngcp-bootstrap-config ngcp-bootstrap-config-redirect_polycom/],
    element_attr => {
        rel => ['tooltip'],
        title => ['Username used to configure bootstrap url on Polycom redirect server.'],
    },
);
has_field 'bootstrap_config_redirect_polycom_password' => (
    type => 'Text',
    required => 0,
    label => 'Polycom password',
    default => '',
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone ngcp-bootstrap-config ngcp-bootstrap-config-redirect_polycom/],
    element_attr => {
        rel => ['tooltip'],
        title => ['Password used to configure bootstrap url on Polycom redirect server.'],
    },
);
has_field 'bootstrap_config_redirect_polycom_profile' => (
    type => 'Text',
    required => 0,
    label => 'Polycom profile',
    default => '',
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone ngcp-bootstrap-config ngcp-bootstrap-config-redirect_polycom/],
    element_attr => {
        rel => ['tooltip'],
        title => ['Preliminary created in ZeroTouch Provisioning console Polycom ZTP profile. Refer to documentation.'],
    },
);
has_field 'bootstrap_config_redirect_snom_user' => (
    type => 'Text',
    required => 0,
    label => 'Snom access key id',
    default => '',
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone ngcp-bootstrap-config ngcp-bootstrap-config-redirect_snom/],
    element_attr => {
        rel => ['tooltip'],
        title => ['Id used to configure bootstrap url on Snom redirect server. Obtained from Snom\'s Secure Redirection and Provisioning Service (SRAPS).'],
    },
);
has_field 'bootstrap_config_redirect_snom_password' => (
    type => 'Text',
    required => 0,
    label => 'Snom access key secret',
    default => '',
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone ngcp-bootstrap-config ngcp-bootstrap-config-redirect_snom/],
    element_attr => {
        rel => ['tooltip'],
        title => ['Secret key used to configure bootstrap url on Snom redirect server. Obtained from Snom\'s Secure Redirection and Provisioning Service (SRAPS).'],
    },
);
has_field 'bootstrap_config_redirect_snom_profile' => (
    type => 'Text',
    required => 0,
    label => 'Snom profile',
    default => '',
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone ngcp-bootstrap-config ngcp-bootstrap-config-redirect_snom/],
    element_attr => {
        rel => ['tooltip'],
        title => ['Profile name used to create or use an existing a profile on Snom redirect server.'],
    },
);
has_field 'bootstrap_config_redirect_snom_product_family' => (
    type => 'Select',
    required => 0,
    label => 'Snom product family',
    options => [
        { label => 'C-Series', value => 'C-Series' },
        { label => 'D-Series', value => 'D-Series' },
        { label => 'M-Series', value => 'M-Series' },
        { label => 'MSC-Series', value => 'MSC-Series' },
    ],
    default => '',
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone ngcp-bootstrap-config ngcp-bootstrap-config-redirect_snom/],
    element_attr => {
        rel => ['tooltip'],
        title => ['The Snom device Product Family. Used to create the profile on Snom redirect server.'],
    },
);
has_field 'bootstrap_config_redirect_grandstream_user' => (
    type => 'Text',
    required => 0,
    label => 'GAPS CID',
    default => '',
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone ngcp-bootstrap-config ngcp-bootstrap-config-redirect_grandstream/],
    element_attr => {
        rel => ['tooltip'],
        title => ['Customer ID for GAPS access. Obtained from Grandstream.'],
    },
);
has_field 'bootstrap_config_redirect_grandstream_password' => (
    type => 'Text',
    required => 0,
    label => 'GAPS Key',
    default => '',
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone ngcp-bootstrap-config ngcp-bootstrap-config-redirect_grandstream/],
    element_attr => {
        rel => ['tooltip'],
        title => ['Customer key for GAPS access. Obtained from Grandstream.'],
    },
);

has_field 'bootstrap_config_redirect_grandstream_gdms_user' => (
    type => 'Text',
    required => 0,
    label => 'GDMS username',
    default => '',
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone ngcp-bootstrap-config ngcp-bootstrap-config-redirect_grandstream_gdms/],
    element_attr => {
        rel => ['tooltip'],
        title => ['Username of the Grandstream Device Management System (GDMS) account used to add the devices and configure their provisioning server.'],
    },
);
has_field 'bootstrap_config_redirect_grandstream_gdms_password' => (
    type => 'Text',
    required => 0,
    label => 'GDMS password',
    default => '',
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone ngcp-bootstrap-config ngcp-bootstrap-config-redirect_grandstream_gdms/],
    element_attr => {
        rel => ['tooltip'],
        title => ['Password of the GDMS account.'],
    },
);
has_field 'bootstrap_config_redirect_grandstream_gdms_client_id' => (
    type => 'Text',
    required => 0,
    label => 'GDMS API client ID',
    default => '',
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone ngcp-bootstrap-config ngcp-bootstrap-config-redirect_grandstream_gdms/],
    element_attr => {
        rel => ['tooltip'],
        title => ['Client ID of the GDMS API developer. Obtained in GDMS under API Developer.'],
    },
);
has_field 'bootstrap_config_redirect_grandstream_gdms_client_secret' => (
    type => 'Text',
    required => 0,
    label => 'GDMS API client secret',
    default => '',
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone ngcp-bootstrap-config ngcp-bootstrap-config-redirect_grandstream_gdms/],
    element_attr => {
        rel => ['tooltip'],
        title => ['Client secret of the GDMS API developer. Obtained in GDMS under API Developer.'],
    },
);
has_field 'bootstrap_config_redirect_grandstream_gdms_server' => (
    type => 'Select',
    required => 0,
    label => 'GDMS region',
    options => [
        { label => 'EU (eu.gdms.cloud)', value => 'eu.gdms.cloud' },
        { label => 'US (www.gdms.cloud)', value => 'www.gdms.cloud' },
    ],
    default => 'eu.gdms.cloud',
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone ngcp-bootstrap-config ngcp-bootstrap-config-redirect_grandstream_gdms/],
    element_attr => {
        rel => ['tooltip'],
        title => ['GDMS region of the account: EU (eu.gdms.cloud) or US (www.gdms.cloud).'],
    },
);
has_field 'bootstrap_config_redirect_grandstream_gdms_org_id' => (
    type => 'Text',
    required => 0,
    label => 'GDMS organization ID',
    default => '',
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone ngcp-bootstrap-config ngcp-bootstrap-config-redirect_grandstream_gdms/],
    element_attr => {
        rel => ['tooltip'],
        title => ['Optional GDMS organization ID. If empty, the default organization of the account is used.'],
    },
);
has_field 'bootstrap_config_redirect_grandstream_gdms_site_id' => (
    type => 'Text',
    required => 0,
    label => 'GDMS site ID',
    default => '',
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone ngcp-bootstrap-config ngcp-bootstrap-config-redirect_grandstream_gdms/],
    element_attr => {
        rel => ['tooltip'],
        title => ['Optional GDMS site ID the devices are added to. If empty, the default site of the organization is used.'],
    },
);

has_field 'bootstrap_config_redirect_ale_user' => (
    type => 'Text',
    required => 0,
    label => 'ALE username',
    default => '',
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone ngcp-bootstrap-config ngcp-bootstrap-config-redirect_ale/],
    element_attr => {
        rel => ['tooltip'],
        title => ['Username used to configure bootstrap url on ALE redirect server. Obtained from ALE.'],
    },
);
has_field 'bootstrap_config_redirect_ale_password' => (
    type => 'Text',
    required => 0,
    label => 'ALE password',
    default => '',
    wrapper_class => [qw/ngcp-devicetype ngcp-devicetype-phone ngcp-bootstrap-config ngcp-bootstrap-config-redirect_ale/],
    element_attr => {
        rel => ['tooltip'],
        title => ['Password used to configure bootstrap url on ALE redirect server. Obtained from ALE.'],
    },
);

has_field 'save' => (
    type => 'Submit',
    value => 'Save',
    element_class => [qw/btn btn-primary/],
    label => '',
);

has_block 'fields' => (
    tag => 'div',
    class => [qw/modal-body/],
    render_list => [qw/vendor model type extensions_num connectable_models linerange linerange_add bootstrap_method bootstrap_uri bootstrap_config_http_sync_method bootstrap_config_http_sync_uri bootstrap_config_http_sync_params bootstrap_config_redirect_panasonic_user bootstrap_config_redirect_panasonic_password bootstrap_config_redirect_yealink_user bootstrap_config_redirect_yealink_password bootstrap_config_redirect_polycom_user bootstrap_config_redirect_polycom_password bootstrap_config_redirect_polycom_profile bootstrap_config_redirect_snom_user bootstrap_config_redirect_snom_password bootstrap_config_redirect_snom_profile bootstrap_config_redirect_snom_product_family bootstrap_config_redirect_grandstream_user bootstrap_config_redirect_grandstream_password bootstrap_config_redirect_grandstream_gdms_user bootstrap_config_redirect_grandstream_gdms_password bootstrap_config_redirect_grandstream_gdms_client_id bootstrap_config_redirect_grandstream_gdms_client_secret bootstrap_config_redirect_grandstream_gdms_server bootstrap_config_redirect_grandstream_gdms_org_id bootstrap_config_redirect_grandstream_gdms_site_id bootstrap_config_redirect_ale_user bootstrap_config_redirect_ale_password front_image front_thumbnail mac_image/],
);

has_block 'actions' => (
    tag => 'div',
    class => [qw/modal-footer/],
    render_list => [qw/save/],
);

sub update_fields {
#IMPORTANT! redefined sub update_fields with no super call disable call of the update_field_list and defaults methods
    my ($self) = @_;

    my $c = $self->ctx;
    return unless($c);

    if($c->stash->{edit_model}) {
        $self->field('front_image')->required(0);
    }
}

1;
# vim: set tabstop=4 expandtab:
