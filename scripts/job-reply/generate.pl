#!/usr/bin/perl
# generate.pl: prints the Mac-side job reply script exactly as the app builds it, from the Swift
# source. It reads `JobReply.script` from Kessik/Features/Assistant/JobReply.swift and fills in its
# interpolations from the same file and from Kessik/SSH/Tmux.swift. check-job-reply.sh compares
# the result with scripts/job-reply/job-reply.pl, and JobReplyTests compares that file with
# `JobReply.script`, so the gate runs the text the app sends.
#
#   scripts/job-reply/generate.pl <repo root>
use strict; use warnings;
my ($root) = @ARGV;
die "usage: generate.pl <repo root>\n" unless defined $root;

sub slurp { open(my $fh, '<:raw', $_[0]) or die "cannot read $_[0]\n"; local $/; my $s = <$fh>; close $fh; return $s; }
my $reply = slurp("$root/Kessik/Features/Assistant/JobReply.swift");
my $tmux = slurp("$root/Kessik/SSH/Tmux.swift");

# Swift constants: raw strings, numbers, plain strings and arrays of plain strings.
sub constants {
    my ($s) = @_; my %v;
    while ($s =~ /^\s*static let (\w+) = #"(.*?)"#\s*$/mg) { $v{$1} = $2; }
    while ($s =~ /^\s*static let (\w+) = (\d+)\s*$/mg) { $v{$1} = $2; }
    while ($s =~ /^\s*static let (\w+) = "((?:[^"\\]|\\.)*)"\s*$/mg) { $v{$1} //= $2; }
    while ($s =~ /^\s*static let (\w+) = \[((?:\s*"[^"\\]*",?)+\s*)\]\s*$/mg) {
        my $name = $1; my $list = $2; $v{$name} = [ $list =~ /"([^"\\]*)"/g ];
    }
    return \%v;
}
my $r = constants($reply);
my $t = constants($tmux);

sub perl_list { return join(', ', map { my $w = $_; $w =~ s/\\/\\\\/g; $w =~ s/'/\\'/g; "'$w'" } @{ $_[0] }); }
sub value {
    my ($expr) = @_;
    if ($expr =~ /^Tmux\.perlList\((Tmux\.)?(\w+)\)\z/) {
        my $v = $1 ? $t->{$2} : $r->{$2};
        die "no list $2\n" unless ref $v eq 'ARRAY';
        return perl_list($v);
    }
    if ($expr =~ /^Tmux\.(\w+)\z/) { die "no Tmux.$1\n" unless defined $t->{$1} && !ref $t->{$1}; return $t->{$1}; }
    if ($expr =~ /^(\w+)\z/) { die "no $1\n" unless defined $r->{$1} && !ref $r->{$1}; return $r->{$1}; }
    die "cannot fill \\#($expr)\n";
}

my ($body, $indent) = $reply =~ /static let script = #"""\n(.*?)\n( *)"""#/s or die "no script in JobReply.swift\n";
$body =~ s/^$indent//mg;
$body =~ s/\\#\(((?:[^()]|\([^()]*\))*)\)/value($1)/ge;
binmode STDOUT, ':raw';
print $body, "\n";
