#!/usr/bin/perl
# Regenerate egm/resources/execution_instructions.md from pristine upstream
# content + the adapter patch set (mirror of sync-from-upstream.sh P2..P5),
# so shipped == apply(patches, upstream) by construction.
# Usage: perl regen_execution_instructions.pl <pristine-upstream-file> <out-file>
# Fails loudly if any anchor is missing (upstream text drifted) or if the
# input is already patched - never emits silently-unpatched output.
use strict; use warnings;
local $/;
@ARGV == 2 or die "usage: perl regen_execution_instructions.pl <pristine-upstream-file> <out-file>\n";
my ($src, $dst) = @ARGV;
open my $in, '<', $src or die "open $src: $!";
my $s = <$in>; close $in;
$s =~ s/\r\n/\n/g;                       # normalize to LF (index content)

die "input already patched (contains a ZCode bullet); pass pristine upstream content\n"
  if $s =~ /\*\*ZCode\*\*: Read/;

my $n;
# P2: drop upstream pathless-fallback bullet
$n = 0 + ($s =~ s/\*   \*\*Pathless `<SKILL>` injection\*\*: If the harness injects a skill without its\n    file path, check `~\/\.gemini\/config\/plugins\/egm\/<path>`\.\n//g);
die "P2 anchor not found - upstream text drifted; update the mirror\n" unless $n;
# P3: insert ZCode path bullet after the Claude bullet
$n = 0 + ($s =~ s/(`\$\{CLAUDE_PLUGIN_ROOT\}\/<path>`\)\.\n)/$1*   **ZCode**: Read `\$\{CLAUDE_PLUGIN_ROOT\}\/resources\/execution_instructions.md`\n    (or `\$\{CLAUDE_PLUGIN_ROOT\}\/<path>`). ZCode substitutes the same plugin-root\n    token in skill bodies; see [ZCode integration](..\/docs\/zcode.md).\n/);
die "P3 anchor not found - upstream text drifted; update the mirror\n" unless $n;
# P4: subagent tool map
$n = 0 + ($s =~ s/Codex: `spawn_agent`\)/Codex: `spawn_agent`; ZCode: `Agent`)/);
die "P4 anchor not found - upstream text drifted; update the mirror\n" unless $n;
# P5: general-purpose dispatch paragraph
$n = 0 + ($s =~ s/(file first\.)( Pass prompts verbatim)/$1 In ZCode, named subagent types from plugins are registered, but their\nfresh-context isolation is not verified for this build, so always use the\ngeneral-purpose dispatch: pass the reviewer the\nresolved absolute path of its persona file (`agents\/<file>.md`) and tell it to\nread that persona first. Dispatch reviewers directly from the main context\n(see [ZCode integration](..\/docs\/zcode.md)); use `egm-synthesizer` only if you\nhave verified nesting works in your environment.$2/);
die "P5 anchor not found - upstream text drifted; update the mirror\n" unless $n;

open my $out, '>', $dst or die "write $dst: $!";
print $out $s; close $out;
print "regenerated $dst\n";
