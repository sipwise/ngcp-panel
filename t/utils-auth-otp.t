use strict;
use warnings;

use Test::More;
use MIME::Base32 qw();

use_ok('NGCP::Panel::Utils::Auth');

# Mocked Catalyst context: verify_otp only needs the debug log.
{
    package Mock::Log;
    sub new { return bless {}, shift }
    sub debug { }
}
{
    package Mock::C;
    sub new { return bless { log => Mock::Log->new }, shift }
    sub log { return $_[0]{log} }
}

my $c = Mock::C->new;

# RFC 6238 appendix B, SHA1 test vectors, truncated to 6 digits.
my $secret = MIME::Base32::encode('12345678901234567890');

sub verify {
    my ($otp, $time) = @_;
    return NGCP::Panel::Utils::Auth::verify_otp($c, $secret, $otp, $time);
}

ok(verify('287082', 59), 'code without leading zero is accepted');
ok(verify('081804', 1111111109), 'code with one leading zero is accepted');
ok(verify('005924', 1234567890), 'code with two leading zeros is accepted');

ok(!verify('81804', 1111111109), 'code with its leading zero missing is rejected');
ok(!verify('287083', 59), 'wrong code is rejected');
ok(!verify('', 59), 'empty code is rejected');
ok(!verify(undef, 59), 'missing code is rejected');

done_testing;
