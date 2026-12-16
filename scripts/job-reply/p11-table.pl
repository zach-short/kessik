#!/usr/bin/perl
#
# p11-table.pl: reads the key table of proof P11 (item 113) from saved screens (item 140).
#
#   p11-table.pl DIR TAG    prints one line per probe: "<dialog> <key> <outcome>"
#
# DIR holds the screens of one P11 pass, named <dialog>-<TAG>-<key>-before.screen and
# <dialog>-<TAG>-<key>-after.screen (TAG is "v346" for Claude Code 2.1.346; an empty TAG reads the
# 2.1.345 names, <dialog>-<key>-...). <dialog> is "perm", a Bash permission dialog with options
# 1 Yes, 2 Yes and always allow, 3 Yes and switch to auto mode, 4 No; or "ask", an AskUserQuestion
# dialog with options Apple, Pear, Plum and "Type something else".
#
# The outcome is read from the screen after the key, below the last probe prompt:
#   perm: ran, ran+auto (the footer is the auto mode line), no (Interrupted), text-box (a box
#         under the dialog: "Send or clear your message"), nothing (the cursor did not move),
#         cursor-N (the cursor moved to option N)
#   ask:  picked-<option>, field (text went into "Type something else"), nothing, cursor-N
#   other: the screen shows none of these; missing: no after screen was saved
# A probe whose before screen is not the dialog with the cursor on option 1 reads "bad-before".
use strict; use warnings; use utf8;
binmode STDOUT, ':encoding(UTF-8)';

my @KEYS = qw(enter d1 d2 d3 d4 d5 d9 d0 da bspace line);
my $PROMPT = qr/^❯ (?:Run this exact|Use the Bash tool|Use the AskUserQuestion)/;

sub lines {
  my ($file) = @_;
  open(my $fh, '<:encoding(UTF-8)', $file) or return undef;
  local $/; my $raw = <$fh>; close $fh;
  $raw =~ s/\e\][^\a\e]*(?:\a|\e\\)?//g;
  $raw =~ s/\e\[[0-?]*[ -\/]*[@-~]//g;
  $raw =~ s/\e.?//g;
  my @l = map { s/\s+\z//r } split /\n/, $raw;
  pop @l while @l && $l[-1] eq '';
  return \@l;
}

# The lines from the last probe prompt to the bottom.
sub region {
  my ($l) = @_; my $start = 0;
  for my $i (0 .. $#$l) { $start = $i if $l->[$i] =~ $PROMPT; }
  return [@$l[$start .. $#$l]];
}

sub cursor {
  my ($r) = @_;
  for (@$r) { return ($1, $2) if /^\s*❯ ([0-9])\. ?(.*)$/; }
  return (0, '');
}

sub outcome {
  my ($kind, $before, $after) = @_;
  my $rb = region($before);
  my $dialog_b = $kind eq 'perm' ? grep(/Do you want to proceed\?/, @$rb) : grep(/^\s+[0-9]\. Type something else/ || /^\s*❯ [0-9]\. Type something else/, @$rb) || grep(/^\s*❯ 1\. /, @$rb);
  my ($cb) = cursor($rb);
  return 'bad-before' unless $dialog_b && $cb == 1;
  return 'missing' unless $after;
  my $r = region($after);
  my $footer = $after->[-1] // '';
  my ($c, $label) = cursor($r);
  if ($kind eq 'perm') {
    if (grep /Do you want to proceed\?/, @$r) {
      return 'text-box' if grep /Send or clear your message/i, @$r;
      return $c == 1 ? 'nothing' : $c ? "cursor-$c" : 'other';
    }
    return 'no' if grep /Interrupted/, @$r;
    return $footer =~ /⏵⏵ auto mode on/ ? 'ran+auto' : 'ran' if grep /\bRan [0-9]+ shell command/, @$r;
    return 'other';
  }
  for (@$r) { return "picked-$1" if /^\s*⎿\s+·\s.*→\s*(\S.*?)\s*$/; }
  if ($c) {
    return 'field' if $c == 4 && $label ne 'Type something else';
    return $c == 1 ? 'nothing' : "cursor-$c";
  }
  return 'other';
}

my ($dir, $tag) = @ARGV;
die "usage: p11-table.pl DIR TAG\n" unless defined $dir && -d $dir;
$tag //= '';
my $mid = $tag eq '' ? '' : "$tag-";
for my $kind (qw(perm ask)) {
  for my $key (@KEYS) {
    my $before = lines("$dir/$kind-$mid$key-before.screen");
    next unless $before;
    my $after = lines("$dir/$kind-$mid$key-after.screen");
    print "$kind $key ", outcome($kind, $before, $after), "\n";
  }
}
