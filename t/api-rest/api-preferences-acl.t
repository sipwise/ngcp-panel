use strict;
use warnings;

use Test::Collection;
use Test::FakeData;
use Test::More;
use JSON ();

my $fake_data = Test::FakeData->new;
my $test_machine = Test::Collection->new(
    name => 'customerpreferences',
);

$fake_data->get_id('subscribers');
delete @{$fake_data->{data}->{subscribers}->{data}}{qw/profile_id profile_set_id/};

$fake_data->{data}->{subscribers}->{data}->{administrative} = 1;
my $subscriberadmin = $fake_data->create('subscribers')->[0];
$subscriberadmin->{content}->{webpassword} = $fake_data->{data}->{subscribers}->{data}->{webpassword};

$fake_data->{data}->{subscribers}->{data}->{administrative} = 0;
my $subscriber = $fake_data->create('subscribers')->[0];
$subscriber->{content}->{webpassword} = $fake_data->{data}->{subscribers}->{data}->{webpassword};

my $cpref_uri = 'api/customerpreferences/'.$subscriberadmin->{content}->{customer_id};
my $spref_uri = 'api/subscriberpreferences/'.$subscriber->{content}->{id};
my $hidden_msg = 'non-existent value \(pointer: /concurrent_max\)';
my ($res, $content);

my $get_prefs = sub {
    my ($uri) = @_;
    $test_machine->runas('admin');
    my (undef, $prefs) = $test_machine->check_item_get($uri);
    return $prefs;
};

diag("preferences not exposed to the customer: set as admin");
$test_machine->runas('admin');
($res, $content) = $test_machine->request_put({ concurrent_max => 5, block_in_clir => JSON::true }, $cpref_uri);
$test_machine->http_code_msg(200, "put customerpreferences with hidden concurrent_max as admin", $res, $content);
($res, $content) = $test_machine->request_put({ concurrent_max => 3 }, $spref_uri);
$test_machine->http_code_msg(200, "put subscriberpreferences with hidden concurrent_max as admin", $res, $content);

diag("subscriberadmin");
$test_machine->set_subscriber_credentials($subscriberadmin->{content});
$test_machine->runas('subscriber');

(undef, $content) = $test_machine->check_item_get($cpref_uri);
ok(!exists $content->{concurrent_max}, "get customerpreferences as subscriberadmin hides concurrent_max");
ok($content->{block_in_clir}, "get customerpreferences as subscriberadmin shows block_in_clir");

($res, $content) = $test_machine->request_put({ block_in_clir => JSON::false, play_announce_before_call_setup => JSON::true }, $cpref_uri);
$test_machine->http_code_msg(200, "put exposed customerpreferences as subscriberadmin", $res, $content);
my $prefs = $get_prefs->($cpref_uri);
is($prefs->{concurrent_max}, 5, "hidden concurrent_max is kept after put as subscriberadmin");
ok(!$prefs->{block_in_clir}, "block_in_clir is updated by put as subscriberadmin");
ok($prefs->{play_announce_before_call_setup}, "play_announce_before_call_setup is set by put as subscriberadmin");

$test_machine->runas('subscriber');
($res, $content) = $test_machine->request_put({ concurrent_max => 99 }, $cpref_uri);
$test_machine->http_code_msg(422, "put hidden customerpreference as subscriberadmin", $res, $content, $hidden_msg);
($res, $content) = $test_machine->request_patch([{ op => 'add', path => '/concurrent_max', value => 98 }], $cpref_uri);
$test_machine->http_code_msg(422, "patch hidden customerpreference as subscriberadmin", $res, $content, $hidden_msg);
($res, $content) = $test_machine->request_patch([{ op => 'add', path => '/concurrent_max', value => 77 }], $spref_uri);
$test_machine->http_code_msg(422, "patch hidden subscriberpreference as subscriberadmin", $res, $content, $hidden_msg);
is($get_prefs->($cpref_uri)->{concurrent_max}, 5, "hidden customer concurrent_max is unchanged");

diag("subscriber");
$test_machine->set_subscriber_credentials($subscriber->{content});
$test_machine->runas('subscriber');
($res, $content) = $test_machine->request_patch([{ op => 'add', path => '/concurrent_max', value => 76 }], $spref_uri);
$test_machine->http_code_msg(422, "patch hidden subscriberpreference as subscriber", $res, $content, $hidden_msg);
is($get_prefs->($spref_uri)->{concurrent_max}, 3, "hidden subscriber concurrent_max is unchanged");

$test_machine->runas('admin');
$test_machine->clear_test_data_all();
undef $fake_data;
undef $test_machine;
done_testing;

# vim: set tabstop=4 expandtab:
