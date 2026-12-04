#!/usr/bin/perl
# Escape unescaped ${CLAUDE_PLUGIN_ROOT} in sync-from-upstream.sh replacement
# strings so perl does not interpolate it to empty string at apply time.
# Context-blind by design: it reviews every unescaped occurrence in the file.
use strict; use warnings;
local $/;
@ARGV == 1 or die "usage: perl fix_script_dollars.pl <sync-from-upstream.sh>\n";
open my $in, '<', $ARGV[0] or die "open $ARGV[0]: $!";
my $s = <$in>; close $in;
my $n = 0 + ($s =~ s/(?<!\\)\$\{CLAUDE_PLUGIN_ROOT\}/\\\$\{CLAUDE_PLUGIN_ROOT\}/g);
open my $out, '>', $ARGV[0] or die "write $ARGV[0]: $!";
print $out $s; close $out;
print "escaped $n occurrence(s)\n";
