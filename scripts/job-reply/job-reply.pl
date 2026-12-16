use strict; use warnings; use utf8; use feature 'unicode_strings';
use Time::HiRes qw(clock_gettime CLOCK_MONOTONIC sleep); use MIME::Base64 qw(decode_base64); use Encode qw(decode encode);
$SIG{HUP} = 'IGNORE'; $SIG{PIPE} = 'IGNORE'; $| = 1;
binmode STDOUT, ':encoding(UTF-8)';
$ENV{PATH} = '/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin';
my $TMUX = 'tmux';
my $LSOF = '/usr/sbin/lsof';
my $MARK = '__KESSIK_REPLY__';
my $BUDGET = 0.150;
my $MAXLEN = 500;
my $MAXBOX = 60;
my $FOOTER = '^\s*(?:(?:⏸ manual mode on|⏵⏵ auto mode on)(?: \(shift\+tab to cycle\))?)?(?:(?: · )?\? for shortcuts)?\s*$'; $FOOTER = qr/$FOOTER/;
my $MARKERS = '(?i)(?:do you want to (?:proceed|make this edit|create|allow)|enter to select|to navigate|esc to cancel|esc to interrupt|tab to amend|ctrl\+c to|press enter|background|for agents|local agent|update installed|update available|/restart|usage limit|limit reached|rate limit|how is claude doing|[0-9]: dismiss|queued|send or clear your message|to stash)'; $MARKERS = qr/$MARKERS/;
my $SPINNER = '^\s*[·✢✳✶✻✽∗*●]\s+\S.*…'; $SPINNER = qr/$SPINNER/;
my $STATUS = '^[·✢✳✶✻✽∗*●] (?!\S+ for [0-9])'; $STATUS = qr/$STATUS/;
my $OPTION = '^(?:\s+❯|\s*❯\s*[0-9０-９]+\.)'; $OPTION = qr/$OPTION/;
my $RULE = '^\s*─{20,}\s*$'; $RULE = qr/$RULE/;
my %VERSIONS = map { $_ => 1 } ('2.1.341', '2.1.345', '2.1.346', '2.1.348');
my $VERPATH = q'^(?:([0-9]+\.[0-9]+\.[0-9]+)|bundles/([0-9]+\.[0-9]+\.[0-9]+)@[0-9a-f]+\.[0-9a-f]+/claude\.app/Contents/MacOS/claude)\z'; $VERPATH = qr/$VERPATH/;
my $BOX = "❯\x{A0}";
sub now { return clock_gettime(CLOCK_MONOTONIC); }
sub done { print "$MARK $_[0]\n"; exit 0; }
sub out { open(my $fh, '-|', @_) or return undef; local $/; my $o = <$fh>; close $fh; return undef if $?; return decode('UTF-8', $o // ''); }
sub screen { return out($TMUX, 'capture-pane', '-p', '-e', '-J', '-t', $_[0]); }
sub press { return system($TMUX, 'send-keys', '-t', @_) == 0; }
sub parse {
  my ($raw) = @_; my (@p, @b, @d); my $dim = 0;
  $raw =~ s/\n\z//;
  for my $line (split /\n/, $raw, -1) {
    my ($p, $b) = ('', ''); push @d, $dim;
    while (length $line) {
      if ($line =~ s/^\e\[([0-?]*)[ -\/]*([@-~])//) {
        next unless $2 eq 'm';
        my @n = map { $_ eq '' ? 0 : $_ + 0 } split /[;:]/, $1, -1; @n = (0) unless @n;
        for (my $i = 0; $i < @n; ) {
          my $v = $n[$i];
          if ($v == 38 || $v == 48 || $v == 58) { my $k = $n[$i + 1] // -1; $i += $k == 5 ? 3 : $k == 2 ? 5 : 2; next; }
          $dim = 1 if $v == 2; $dim = 0 if $v == 0 || $v == 22; $i++;
        }
      } elsif ($line =~ s/^\e\][^\a\e]*(?:\a|\e.?)?//s) {
      } elsif ($line =~ s/^\e.?//s) {
      } elsif ($line =~ s/^([^\e]+)//) { $p .= $1; $b .= $1 unless $dim; }
    }
    push @p, $p; push @b, $b;
  }
  return (\@p, \@b, \@d);
}
sub boxtext {
  my @t = @_; return '' unless @t;
  $t[0] = index($t[0], $BOX) == 0 ? substr($t[0], length $BOX) : '';
  for my $k (1 .. $#t) { $t[$k] =~ s/^  //; }
  my $x = join(' ', @t); $x =~ s/^[ \t\x{A0}]+|[ \t\x{A0}]+$//g; return $x;
}
sub classify {
  my ($pl, $br, $ds) = parse($_[0]); my @p = @$pl; my @b = @$br; my @d = @$ds;
  while (@p && $p[-1] =~ /^\s*$/) { pop @p; pop @b; pop @d; }
  my $n = @p; my @no = ('unknown', '', '', []);
  return @no unless $n >= 4 && $p[-1] =~ $FOOTER && $p[-2] =~ $RULE;
  my $start = -1;
  for (my $i = $n - 3; $i >= 1 && $i >= $n - 3 - $MAXBOX; $i--) { if (index($p[$i], $BOX) == 0) { $start = $i; last; } }
  return @no unless $start >= 1 && $p[$start - 1] =~ $RULE && !$d[$start];
  for my $k ($start + 1 .. $n - 3) { return @no unless index($p[$k], '  ') == 0; }
  my $rules = 0;
  for my $k (0 .. $n - 1) {
    next if $k >= $start && $k <= $n - 3;
    my $l = $p[$k];
    $rules++ if $l =~ $RULE;
    return @no if index($l, $BOX) == 0 || $l =~ $MARKERS || $l =~ $SPINNER || $l =~ $STATUS || $l =~ $OPTION;
  }
  return @no unless $rules == 2;
  my $bt = boxtext(@b[$start .. $n - 3]); my $pt = boxtext(@p[$start .. $n - 3]);
  my @above = map { my $x = $_; $x =~ s/\s+\z//; $x } @p[0 .. $start - 2];
  pop @above while @above && $above[-1] eq '';
  return ($bt eq '' ? 'idle-empty' : 'idle-text', $bt, $pt, \@above);
}
sub squash { my $x = $_[0]; $x =~ s/\s+//g; return $x; }
sub still_above {
  my ($before, $after) = @_; my ($nb, $na) = (scalar @$before, scalar @$after);
  return 0 if $na > $nb;
  for my $k (0 .. $na - 1) { return 0 unless $after->[$k] eq $before->[$nb - $na + $k]; }
  return 1;
}
sub read_pane { my $r = screen($_[0]); return defined $r ? classify($r) : ('unknown', '', '', []); }
my ($mode, $session, $b64, $pa, $pb) = @ARGV;
$mode //= '';
if ($mode eq 'classify') {
  local $/; my $raw = <STDIN>; my ($s, $t) = classify(decode('UTF-8', $raw // ''));
  print "$MARK $s\n$t\n"; exit 0;
}
done('not-sent args') unless $mode eq 'send' && defined $session && $session =~ /^job-[0-9]{1,9}\z/
  && defined $b64 && $b64 =~ m{^[A-Za-z0-9+/=]+\z};
for ($pa, $pb) { $_ = 0 unless defined $_ && /^[0-9]{1,3}(?:\.[0-9]{1,3})?\z/; }
my $text = eval { decode('UTF-8', decode_base64($b64), Encode::FB_CROAK) };
done('not-sent text') unless defined $text && length($text) >= 1 && length($text) <= $MAXLEN
  && $text !~ /[\p{Cc}\p{Cf}\p{Zl}\p{Zp}\p{Cs}\p{Co}\p{Cn}]/ && $text !~ /^[\/!#&?]/ && $text !~ /^\p{Nd}/
  && $text !~ /\\\z/ && $text !~ /\@/ && $text !~ /^\s/ && $text !~ /\s\z/;
my $list = out($TMUX, 'list-panes', '-s', '-t', "=$session", '-F', '#{pane_id} #{pane_pid} #{pane_in_mode}');
done('not-sent identity') unless defined $list;
my @rows = grep { length } split /\n/, $list;
done('not-sent identity') unless @rows == 1 && $rows[0] =~ /^(%[0-9]+) ([0-9]+) 0\z/;
my ($pane, $pid) = ($1, $2);
my $home = (getpwuid($<))[7];
my $dir = "$home/.local/share/claude/versions/";
my $exe = out($LSOF, '-a', '-p', $pid, '-d', 'txt', '-Fn');
my ($path) = defined $exe ? $exe =~ /^n(.*)$/m : ();
my $ver = defined $path && index($path, $dir) == 0 && substr($path, length $dir) =~ $VERPATH ? ($1 // $2) : undef;
done('not-sent identity') unless defined $ver && $VERSIONS{$ver};
my $t0 = now();
my ($s0, undef, undef, $above0) = read_pane($pane);
done('not-sent screen') unless $s0 eq 'idle-empty';
sleep $pa if $pa > 0;
done('not-sent late') if now() - $t0 > $BUDGET;
my $lit = $text; $lit =~ s/;\z/\\;/;
my $typed = press($pane, '-l', '--', encode('UTF-8', $lit));
my $want = squash($text);
my ($ok, $gone) = (0, !$typed);
while ($typed) {
  my ($s, $t, $pt, $ab) = read_pane($pane);
  if ($s eq 'unknown' || !still_above($above0, $ab)) { $gone = 1; last; }
  if ($s eq 'idle-text' && squash($t) eq $want && squash($pt) eq $want) { $ok = 1; last; }
  last if now() - $t0 > $BUDGET;
  sleep 0.003;
}
done('text-left changed') if $gone;
if ($ok) {
  sleep $pb if $pb > 0;
  if (now() - $t0 <= $BUDGET) {
    press($pane, 'Enter');
    my $ms = (now() - $t0) * 1000;
    my $until = now() + 1.0;
    while (1) {
      my $r = screen($pane);
      if (defined $r) {
        my ($s, undef, $pt) = classify($r);
        done(sprintf('sent %d', $ms)) unless $s eq 'idle-text' && squash($pt) eq $want;
      }
      last if now() > $until;
      sleep 0.01;
    }
    done('unconfirmed');
  }
}
my ($s, $t, $pt, $ab) = read_pane($pane);
if ($s eq 'idle-text' && still_above($above0, $ab) && index($want, squash($pt)) == 0) {
  press($pane, '-N', length($text), 'BSpace');
  my $until = now() + 0.5;
  while (1) {
    my ($s2, undef, undef, $ab2) = read_pane($pane);
    done(sprintf('cleared %d', (now() - $t0) * 1000)) if $s2 eq 'idle-empty' && still_above($above0, $ab2);
    last if now() > $until;
    sleep 0.01;
  }
  done('text-left clear');
}
done('text-left late');
