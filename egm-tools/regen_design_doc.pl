#!/usr/bin/perl
# Regenerate egm/skills/egm-draft/references/design_doc.md from pristine
# upstream content using the exact P8 conversion from sync-from-upstream.sh,
# so shipped == apply(patches, upstream) by construction.
# Usage: perl regen_design_doc.pl <pristine-upstream-file> <out-file>
# Fails loudly if the input has no template comments (not pristine upstream).
use strict; use warnings;
local $/;
@ARGV == 2 or die "usage: perl regen_design_doc.pl <pristine-upstream-file> <out-file>\n";
my ($src, $dst) = @ARGV;
open my $in, '<', $src or die "open $src: $!";
my $s = <$in>; close $in;
$s =~ s/\r\n/\n/g;                       # normalize to LF (index content)
die "no template comments found - input is not pristine upstream content\n"
  unless $s =~ /<!--/;
my $n = 0 + ($s =~ s{<!--\s*(.*?)\s*-->}{ my $t = $1; $t =~ s/\s*\r?\n\s*/ "\n > " /ge; " > $t\n" }ges);
die "P8 conversion matched nothing\n" unless $n;
open my $out, '>', $dst or die "write $dst: $!";
print $out $s; close $out;
print "regenerated $dst\n";
