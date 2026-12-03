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

_step3_section() {
    sed -n '/^### Step 3: Present findings and gate/,/^### Step 4:/p' "$RANGER_SKILL"
}

_step1_section() {
    sed -n '/^### Step 1: Identify the PR/,/^### Step 1b:/p' "$RANGER_SKILL"
}

_flat() {
    tr '\n' ' ' <"$1" | tr -s ' '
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
    ! grep -qF '6-agent' "$RANGER_SKILL" || return 1
    ! grep -qiE '(drop|discard|filter|exclud|remov|cut|omit)[^.]*(below|under|<|less than) ?[0-9]+' "$RANGER_AGENT" || return 1
    ! grep -qiE '(drop|discard|filter|exclud|remov|cut|omit)[^.]*(below|under|<|less than) ?[0-9]+' "$RANGER_SKILL" || return 1
    ! grep -qiE 'scoring (below|under)' "$RANGER_AGENT" "$RANGER_SKILL"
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
        '`DELTA ONLY` is what a delta review reports where a full review would say READY, and it is never posted' \
        'A readiness verdict needs a full pass at the current head' \
        'It is not posted as a `No blockers` verdict'; do
        grep -qF -- "$p" "$RANGER_SKILL" || { echo "missing: $p"; return 1; }
    done
    grep -qF 'READY / NEEDS CHANGES / BLOCKED / DELTA ONLY' "$RANGER_AGENT" || return 1
    grep -qF 'A delta review never reports READY' "$RANGER_AGENT"
}

@test "the auditor runs the reviewer skill in its own context and asks for a full pass at the ready gate" {
    local flat
    flat="$(_flat "$AUDITOR_SKILL")"
    grep -qF 'in this context, by invoking the skill, not by wrapping the skill in a subagent' <<<"$flat" || return 1
    grep -qF '`scope: full` when this audit gates a non-draft PR or a draft-to-ready' <<<"$flat"
}

@test "the gate shows coverage before the verdict" {
    local s cov menu verdict
    s="$(_step3_section)"
    cov="$(grep -nF 'Lead with the coverage line' <<<"$s" | head -n 1 | cut -d: -f1)"
    verdict="$(grep -nF 'Finders: 9 launched' <<<"$s" | head -n 1 | cut -d: -f1)"
    menu="$(grep -nF 'Review complete. What next?' <<<"$s" | head -n 1 | cut -d: -f1)"
    [ -n "$cov" ] && [ -n "$verdict" ] && [ -n "$menu" ] || return 1
    [ "$cov" -lt "$verdict" ] && [ "$verdict" -lt "$menu" ] || return 1
    grep -qF 'Lead with the coverage line, so the user sees how much of the diff was read before reading the verdict' <<<"$s"
}

@test "an angle with no completed finder is listed, blocks READY and is offered for relaunch" {
    local s3 s p
    s="$(_launch_section)"
    for p in 'An angle with no completed finder' '`Angles not run:`' \
        'for a per-group angle, any file group' \
        'While `Not reviewed:` or `Angles not run:` has an entry, the merge-readiness verdict cannot be READY and the `a` (approve) option is not offered' \
        'the gate offers to relaunch the missing angle' 'an autonomous caller reports it'; do
        grep -qF -- "$p" <<<"$s" || { echo "missing: $p"; return 1; }
    done
    s3="$(_step3_section)"
    grep -qF 'angles 7/7' <<<"$s3" || return 1
    grep -qF 'an angle is listed under `Angles not run:`' "$RANGER_AGENT"
}

@test "a finder return is classified by the turn-cap protocol before it is called failed" {
    local s ret p
    s="$(_launch_section)"
    for p in '~/.claude/_shared/agent-turn-cap-warning.md' 'harness turn-limit note' \
        'suspected truncation' 'not resumed' '`<<task-complete>>`'; do
        grep -qF -- "$p" <<<"$s" || { echo "missing in skill: $p"; return 1; }
    done
    ret="$(sed -n '/^### What a finder returns/,/^## Confidence-Based Filtering/p' "$RANGER_AGENT")"
    grep -qF '<<task-complete>>' <<<"$ret" || return 1
    ! grep -qF 'and nothing else' <<<"$ret"
}

@test "set-aside generated files still get a hand-edit check by the conventions finder" {
    local s conv p
    s="$(_launch_section)"
    for p in 'Set aside: <paths of the generated, vendored, lock and snapshot files, or "none">' \
        'was it regenerated by its tool in this PR' 'edited by hand' 'the hand-edit check ran'; do
        grep -qF -- "$p" <<<"$s" || { echo "missing in skill: $p"; return 1; }
    done
    conv="$(sed -n '/^7\. \*\*`conventions`/,/^### What a finder returns/p' "$RANGER_AGENT")"
    grep -qF 'Set aside:' <<<"$conv" || return 1
    grep -qF 'was it regenerated by its tool in this PR' <<<"$conv" || return 1
    grep -qF 'reported under the Escalation rule' <<<"$conv"
}

@test "each finder is launched with the exact phrase the portable launch section resolves" {
    local phrase s
    phrase="$(_flat "$DOTFILES_DIR/.claude/_shared/portable/launch.md" | grep -oE 'launch the `\{\{AGENT\}\}` agent via the Agent tool' | head -n 1)"
    [ -n "$phrase" ] || return 1
    phrase="${phrase//\{\{AGENT\}\}/ranger-reviewer}"
    s="$(_flat <(_launch_section))"
    grep -qF -- "$phrase" <<<"$s" || { echo "missing: $phrase"; return 1; }
    grep -qF 'launch the `ranger-reviewer` agent via the Agent tool once per finder' <<<"$s"
}

@test "the fallback and single-pass paths keep their own coverage ledger and run no gap pass" {
    local s p
    s="$(_launch_section)"
    for p in 'on the fallback path the orchestrator keeps its own coverage ledger in the same three-part form' \
        "on the single-pass shape the single Ranger's ledger is the coverage table" \
        'No gap pass runs on either path' \
        'A deleted file is covered when its base version is read' \
        'Binary and image files are set aside like generated files'; do
        grep -qiF -- "$p" <<<"$s" || { echo "missing: $p"; return 1; }
    done
    grep -qF 'A deleted file is covered when its base version is read' "$RANGER_AGENT"
}

@test "DELTA ONLY replaces READY only: a delta review with findings reports BLOCKED or NEEDS CHANGES" {
    local flat p
    flat="$(_flat "$RANGER_SKILL")"
    for p in 'A delta review with blocking or important findings reports BLOCKED or NEEDS CHANGES like any review' \
        'its verdict sentence says it covers only `<old-sha>..<head-sha>`' \
        '`DELTA ONLY` is what a delta review reports where a full review would say READY, and it is never posted'; do
        grep -qF -- "$p" <<<"$(_step1_section | tr '\n' ' ' | tr -s ' ')" || { echo "missing in step 1: $p"; return 1; }
    done
    grep -qF 'reports `DELTA ONLY` where a full review would say READY' <<<"$(_step3_section | tr '\n' ' ' | tr -s ' ')" || return 1
    flat="$(_flat "$RANGER_AGENT")"
    for p in 'A delta review with blocking or important findings reports BLOCKED or NEEDS CHANGES' \
        '`DELTA ONLY` is what a delta review reports where a full review would say READY, and it is never posted' \
        'a delta review with findings posts as `Needs changes` or `Blocked`, its verdict sentence saying it covers only `<old-sha>..<head-sha>`'; do
        grep -qF -- "$p" <<<"$flat" || { echo "missing in agent: $p"; return 1; }
    done
    ! grep -qF 'Merge Readiness is `DELTA ONLY` for a delta review' <<<"$flat"
}

@test "the more-than-half-failed abort applies to the first-pass waves, not the gap pass" {
    local s
    s="$(_launch_section | tr '\n' ' ' | tr -s ' ')"
    grep -qF 'The abort applies to the first-pass waves only' <<<"$s" || return 1
    grep -qF 'in the gap pass a failed finder'"'"'s files go under `Not reviewed:`' <<<"$s"
}

@test "ranger carries no scoring-design leftovers, and Scout keeps its own wording" {
    local step3
    ! grep -qF 'confidence-scored findings' "$RANGER_AGENT" || return 1
    ! grep -qF 'survives confidence filtering' "$RANGER_AGENT" || return 1
    ! grep -qF 'scores confidence' "$RANGER_SKILL" || return 1
    step3="$(_step3_section)"
    ! grep -qF 'included in the findings above with confidence scores' <<<"$step3" || return 1
    grep -qF 'included in the findings above with confidence scores' "$DOTFILES_DIR/.claude/skills/scout-reviewer/SKILL.md" || return 1
    grep -qF 'scores confidence' "$DOTFILES_DIR/.claude/skills/scout-reviewer/SKILL.md"
}

@test "posting is offered only for a single-pass review, and the Other groups line is explained to finders" {
    local launched
    grep -qF 'Offer to post comments on the author'"'"'s behalf** in a single-pass review only' "$RANGER_AGENT" || return 1
    launched="$(sed -n '/^### How you are launched/,/^### 1a\./p' "$RANGER_AGENT" | tr '\n' ' ' | tr -s ' ')"
    grep -qF '`Other groups:`' <<<"$launched" || return 1
    grep -qF 'files that belong to other finders; read them only to follow a caller or callee' <<<"$launched"
}

@test "scout is unchanged: it keeps its own analysis and scoring" {
    grep -qF 'Filter out any issue scoring below 80' "$SCOUT_AGENT"
}
