# WallJump: check-job-reply.sh loads it into each send scenario (perl -MWallJump). After the first
# reading of any clock, the wall clock steps back one hour, as an NTP fix or a manual change can
# do. The monotonic clock does not move. A script that times its deadline with the wall clock then
# sees a negative time and types or presses Enter after its deadline, and the scenarios with a
# pause catch it.
package WallJump;
use strict; use warnings;
use Time::HiRes ();
my $step = 0;
sub back { my $v = shift; my $s = $step; $step = 3600; return $v - $s; }
my $gettime = \&Time::HiRes::clock_gettime;
my $hires = \&Time::HiRes::time;
my $gtod = \&Time::HiRes::gettimeofday;
{
  no warnings 'redefine';
  *Time::HiRes::clock_gettime = sub (;$) {
    my $c = @_ ? $_[0] : Time::HiRes::CLOCK_REALTIME();
    my $v = $gettime->(@_);
    return $c == Time::HiRes::CLOCK_MONOTONIC() ? $v : back($v);
  };
  *Time::HiRes::time = sub () { return back($hires->()); };
  *Time::HiRes::gettimeofday = sub () {
    my $v = back(scalar $gtod->());
    return wantarray ? (int($v), int(($v - int($v)) * 1e6)) : $v;
  };
  *CORE::GLOBAL::time = sub () { return int(back(CORE::time())); };
}
1;
