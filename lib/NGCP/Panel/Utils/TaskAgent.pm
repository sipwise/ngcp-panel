package NGCP::Panel::Utils::TaskAgent;

use Sipwise::Base;
use JSON qw(decode_json encode_json);
use Redis;
use Sys::Hostname qw(hostname);
use Time::HiRes qw(time);
use UUID;

sub invoke_task {
    my ($c, %params) = @_;

    my $initial_timeout = 2;
    my $max_timeout = 10;
    my $task = $params{task};
    my $uuid = _uuid();
    my $feedback = "$params{feedback_channel}-" . _uuid();
    my $request = {
        uuid => $uuid,
        task => $task,
        src => hostname(),
        dst => $params{dst} // '*|state=active;role=proxy',
        options => {feedback_channel => $feedback},
        data => encode_json($params{data} // {}),
    };

    # each node answers with 'accepted' and later with 'done' or 'error',
    # or only with 'rejected', so the nodes are counted by their responses
    my ($accepted, $completed) = (0, 0);

    my $sub = Redis->new(server => $c->config->{redis}->{central_url}, cnx_timeout => 3);
    try {
        $sub->subscribe($feedback, sub {
            my ($message) = @_;
            my $response = decode_json($message);
            return unless ($response->{ref} // '') eq $uuid;

            my $status = $response->{status} // '';
            my $src = $response->{src} // '';
            my $reason = $response->{reason} // 'Unknown error';
            if ($status eq 'accepted') {
                $accepted++;
            } elsif ($status eq 'rejected') {
                $accepted++;
                $completed++;
                $c->log->error("Task $task rejected on $src: $reason");
            } elsif ($status eq 'error') {
                $completed++;
                $c->log->error("Task $task failed on $src: $reason");
            } elsif ($status eq 'done') {
                $completed++;
                $c->log->debug("Task $task done on $src");
            }
        });

        my $pub = $c->redis_get_connection({database => $c->config->{'Plugin::Session'}->{redis_db}})
            // die "Failed to connect to central redis url " . $c->config->{redis}->{central_url} . "\n";
        $pub->publish('ngcp-task-agent-redis', encode_json($request));

        my $start = time;
        while (1) {
            $sub->wait_for_messages(0.1);
            my $elapsed = time - $start;
            if ($completed > 0 && $completed >= $accepted) {
                $c->log->debug("Task $task completed on all nodes (feedback channel $feedback)");
                last;
            }
            if ($accepted == 0 && $elapsed > $initial_timeout) {
                $c->log->error("Task $task got no response within $initial_timeout s (feedback channel $feedback)");
                last;
            }
            if ($elapsed > $max_timeout) {
                $c->log->info("Task $task still running after $max_timeout s, not waiting for it (feedback channel $feedback)");
                last;
            }
        }
    } catch ($e) {
        $sub->quit;
        die $e;
    }
    $sub->quit;
    return;
}

sub delete_domain_permanent_locations {
    my ($c, $domain) = @_;

    return unless $c->config->{redis}->{usrloc};

    invoke_task($c,
        task => 'redis_delete_permanent_registrations',
        feedback_channel => 'ngcp-panel-redis-delete-permanent-registrations',
        data => {domains => $domain},
    );
    return;
}

sub _uuid {
    my ($uuid_bin, $uuid_string);
    UUID::generate($uuid_bin);
    UUID::unparse($uuid_bin, $uuid_string);
    return $uuid_string;
}

1;

# vim: set tabstop=4 expandtab:
