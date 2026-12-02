#!/usr/bin/env bats
# Wording and structure pins for Ranger's finder fan-out: the skill launches
# one finder per angle, finders report unfiltered candidates with a coverage
# ledger, unread files block a READY verdict, and a delta review cannot stand
# in for a full one. No model runs here; these keep a rewrite from quietly
# putting the fan-out back inside the agent or restoring a confidence cut.
#
# Run with: bats tests/reviewer-finders.bats

setup() {
    DOTFILES_DIR="$(realpath "$BATS_TEST_DIRNAME/..")"
    export DOTFILES_DIR
    RANGER_SKILL="$DOTFILES_DIR/.claude/skills/ranger-reviewer/SKILL.md"
    RANGER_AGENT="$DOTFILES_DIR/.claude/agents/ranger-reviewer.md"
    SCOUT_AGENT="$DOTFILES_DIR/.claude/agents/scout-reviewer.md"
    AUDITOR_SKILL="$DOTFILES_DIR/.claude/skills/code-auditor/SKILL.md"
    TIERS="$DOTFILES_DIR/.claude/_shared/model-tiers.md"
    ANGLES="correctness breaking-inputs parity fail-open impact tests conventions"
}

_launch_section() {
    sed -n '/^### Step 2: Launch the finders/,/^### Step 2a:/p' "$RANGER_SKILL"
}

_skeptic_section() {
    sed -n '/^### Step 2b: Skeptic pass/,/^### Step 2c:/p' "$RANGER_SKILL"
}

_line_of() {
    grep -nF -- "$1" "$2" | head -n 1 | cut -d: -f1
}

@test "the skill, not the agent, launches the finders" {
    local s
    s="$(_launch_section)"
    [ -n "$s" ] || return 1
    grep -qF 'it launches the finders itself' <<<"$s" || return 1
    grep -qF 'subagent_type: "ranger-reviewer"' <<<"$s" || return 1
    grep -qF 'in a single message' <<<"$s" || return 1
    grep -qF 'Do not launch sub-agents of your own' "$RANGER_AGENT" || return 1
    grep -qF 'Do not use the **Agent tool**' "$RANGER_AGENT"
}

@test "the launch step sits between the intent block and requirements coverage" {
    local a b c
    a="$(_line_of '### Step 1d: Gather the motivation brief and prior comments' "$RANGER_SKILL")"
    b="$(_line_of '### Step 2: Launch the finders' "$RANGER_SKILL")"
    c="$(_line_of '### Step 2a: Requirements Coverage (conditional)' "$RANGER_SKILL")"
    [ -n "$a" ] && [ -n "$b" ] && [ -n "$c" ] || return 1
    [ "$a" -lt "$b" ] && [ "$b" -lt "$c" ]
}

@test "all seven angles are defined in the agent, in order, and named in the launch template" {
    local s angle n prev=0
    s="$(_launch_section)"
    for angle in $ANGLES; do
        n="$(_line_of "**\`$angle\` —" "$RANGER_AGENT")"
        [ -n "$n" ] || { echo "angle not defined in agent: $angle"; return 1; }
        [ "$n" -gt "$prev" ] || { echo "angle out of order: $angle"; return 1; }
        prev="$n"
        grep -qF -- "$angle" <<<"$s" || { echo "angle missing from launch template: $angle"; return 1; }
    done
    grep -qF 'Angle: <correctness | breaking-inputs | parity | fail-open | impact | tests | conventions>' <<<"$s"
}

@test "ranger has no shallow scan, no per-issue scoring pass and no confidence cut" {
    ! grep -qiF 'shallow scan' "$RANGER_AGENT" || return 1
    ! grep -qF 'Filter out any issue scoring below 80' "$RANGER_AGENT" || return 1
    ! grep -qF 'using a Haiku agent per issue' "$RANGER_AGENT" || return 1
    ! grep -qF 'filters below 80' "$RANGER_SKILL" || return 1
    ! grep -qF '6-agent' "$RANGER_AGENT" || return 1
    ! grep -qF '6-agent' "$RANGER_SKILL"
}

@test "finders report every candidate and nothing upstream of the skeptic drops one for uncertainty" {
    local s
    s="$(_launch_section)"
    grep -qF 'Do not filter your own candidates' "$RANGER_AGENT" || return 1
    grep -qF 'Rate severity by consequence, not by how sure you are' "$RANGER_AGENT" || return 1
    grep -qF 'Nothing else is removed here' <<<"$s" || return 1
    grep -qF 'No candidate is dropped for a low evidence level' <<<"$s"
}

@test "each finding carries a failure scenario and one of three evidence levels" {
    local level
    grep -qF 'Failure: <the inputs or state> → <the wrong result>' "$RANGER_AGENT" || return 1
    grep -qF 'evidence: <ran | traced | inferred>' "$RANGER_AGENT" || return 1
    for level in '**`ran`**' '**`traced`**' '**`inferred`**'; do
        grep -qF -- "$level" "$RANGER_AGENT" || { echo "evidence level undefined: $level"; return 1; }
    done
}

@test "a finder may run throwaway snippets but never writes to the checkout" {
    grep -qF 'Run it when reading is not enough' "$RANGER_AGENT" || return 1
    grep -qF 'Never create or change a file in the checkout' "$RANGER_AGENT" || return 1
    grep -qF 'never call a network service from a snippet' "$RANGER_AGENT"
}

@test "the breaking-inputs angle names the look-alike value and the false positive" {
    local s
    s="$(sed -n '/^2\. \*\*`breaking-inputs`/,/^3\. \*\*`parity`/p' "$RANGER_AGENT")"
    [ -n "$s" ] || return 1
    grep -qF 'an ordinary value that happens to look like the special case' <<<"$s" || return 1
    grep -qF 'tabs and newlines, not only spaces' <<<"$s" || return 1
    grep -qF 'non-English' <<<"$s" || return 1
    grep -qF 'the false positive is the finding' <<<"$s"
}

@test "the parity angle covers sibling paths and double delivery" {
    local s
    s="$(sed -n '/^3\. \*\*`parity`/,/^4\. \*\*`fail-open`/p' "$RANGER_AGENT")"
    [ -n "$s" ] || return 1
    grep -qF 'find every sibling that must carry it' <<<"$s" || return 1
    grep -qF 'delivered through two channels' <<<"$s" || return 1
    grep -qF 'select them differently' <<<"$s"
}

@test "the fail-open angle covers skipped checks and call volume against a time limit" {
    local s
    s="$(sed -n '/^4\. \*\*`fail-open`/,/^5\. \*\*`impact`/p' "$RANGER_AGENT")"
    [ -n "$s" ] || return 1
    grep -qF 'read as "everything"' <<<"$s" || return 1
    grep -qF 'skipped, not failed' <<<"$s" || return 1
    grep -qF 'items × runs × retries' <<<"$s"
}

@test "every finder ends with a coverage ledger" {
    local p
    for p in '### Coverage' 'Read in full:' 'Read in part:' 'Not read:' 'The ledger is not optional'; do
        grep -qF -- "$p" "$RANGER_AGENT" || { echo "missing: $p"; return 1; }
    done
}

@test "coverage: partial reads do not count, a gap pass runs once, unread files block READY" {
    local s p
    s="$(_launch_section)"
    for p in 'lists it under `Read in full`' '`Read in part` and `Not read` do not count' \
        'Gap pass' 'This runs once' 'Not reviewed:' 'cannot be READY' \
        'returns no coverage ledger'; do
        grep -qF -- "$p" <<<"$s" || { echo "missing: $p"; return 1; }
    done
    grep -qF 'never READY while a changed source file is under `Not read`' "$RANGER_AGENT"
}

@test "a large diff is split into file groups and the launch count is stated first" {
    local s p
    s="$(_launch_section)"
    for p in 'File groups' 'Every changed source file is in exactly one group' \
        '`correctness` and `breaking-inputs` once per group' 'Say the launch count before launching' \
        'waves of at most 16' 'ask before launching'; do
        grep -qF -- "$p" <<<"$s" || { echo "missing: $p"; return 1; }
    done
}

@test "the fallback when no agents can be launched is stated, never silent" {
    local s
    s="$(_launch_section)"
    grep -qF 'Fan-out unavailable: every angle ran in one context' <<<"$s" || return 1
    grep -qF 'Never fall back silently' <<<"$s" || return 1
    grep -qF 'Single-pass review: all angles in one context' "$RANGER_AGENT"
}

@test "the launch template carries no pinned model id and only conventions overrides the tier" {
    local s
    s="$(_launch_section)"
    ! grep -qE 'claude-[a-z]+-[0-9]' <<<"$s" || return 1
    grep -qF 'The `conventions` finder takes `model: "sonnet"`' <<<"$s" || return 1
    grep -qF '**Finders**' "$TIERS"
}

@test "the skeptic can raise severity and what it notices becomes a traced candidate" {
    local s
    s="$(_skeptic_section)"
    [ -n "$s" ] || return 1
    grep -qF 'Severity moves up as well as down' <<<"$s" || return 1
    grep -qF 'becomes a candidate: it gets the full Step 2c trace' <<<"$s" || return 1
    grep -qF 'drafted only when that trace confirms it' <<<"$s" || return 1
    grep -qF 'nothing upstream of it removes a candidate for being uncertain' <<<"$s"
}

@test "a delta review never reports READY and a readiness verdict needs a full pass at the head" {
    local p
    for p in 'Scope: full or delta' 'is the default, re-reviews included' \
        "A delta review's merge readiness is \`DELTA ONLY\`" \
        'A readiness verdict needs a full pass at the current head' \
        'It is not posted as a `No blockers` verdict'; do
        grep -qF -- "$p" "$RANGER_SKILL" || { echo "missing: $p"; return 1; }
    done
    grep -qF 'READY / NEEDS CHANGES / BLOCKED / DELTA ONLY' "$RANGER_AGENT" || return 1
    grep -qF 'A delta review never reports READY' "$RANGER_AGENT"
}

@test "the auditor runs the reviewer skill in its own context and asks for a full pass at the ready gate" {
    grep -qF 'not by' "$AUDITOR_SKILL" || return 1
    grep -qF 'wrapping the skill in a subagent' "$AUDITOR_SKILL" || return 1
    grep -qF '`scope: full` when this audit gates a non-draft PR or a draft-to-ready' "$AUDITOR_SKILL"
}

@test "the gate shows coverage before the verdict" {
    grep -qF 'Finders: 9 launched · 14 candidates · coverage 23/23 source files' "$RANGER_SKILL" || return 1
    grep -qF 'Lead with the coverage line' "$RANGER_SKILL"
}

@test "scout is unchanged: it keeps its own analysis and scoring" {
    grep -qF 'Filter out any issue scoring below 80' "$SCOUT_AGENT"
}
