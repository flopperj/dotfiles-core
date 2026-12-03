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

_step4_section() {
    sed -n '/^### Step 4: Post comments/,/^### Gate rules/p' "$RANGER_SKILL"
}

_step2a_section() {
    sed -n '/^### Step 2a:/,/^### Step 2b:/p' "$RANGER_SKILL"
}

_ln() {
    grep -nF -- "$1" <<<"$2" | head -n 1 | cut -d: -f1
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
    local V='(only|keep|kept|keeps|retain|report|surviv)' f pat sample
    local -a pats=(
        "$V[^.]*(scor|confidence|rated)[^.]*[0-9]{2,3} ?(\+|or (above|higher|more|over)|and (above|up|over))"
        "$V[^.]*(clear|exceed|reach|meet)(s|ing)? (a |the )?([a-z]+ ){0,3}[0-9]{2,3}"
        "$V[^.]*(scor|confidence|rated)[^.]*(at least|at or above|>=|≥|above|over) ?[0-9]{2,3}"
        "$V[^.]*(at least|at or above|>=|≥) ?[0-9]{2,3}[^.]*(scor|confidence|rated)"
    )
    ! grep -qiF 'shallow scan' "$RANGER_AGENT" || return 1
    ! grep -qF 'Filter out any issue scoring below 80' "$RANGER_AGENT" || return 1
    ! grep -qF 'using a Haiku agent per issue' "$RANGER_AGENT" || return 1
    ! grep -qF 'filters below 80' "$RANGER_SKILL" || return 1
    ! grep -qF '6-agent' "$RANGER_AGENT" || return 1
    ! grep -qF '6-agent' "$RANGER_SKILL" || return 1
    ! grep -qiE '(drop|discard|filter|exclud|remov|cut|omit)[^.]*(below|under|<|less than) ?[0-9]+' "$RANGER_AGENT" || return 1
    ! grep -qiE '(drop|discard|filter|exclud|remov|cut|omit)[^.]*(below|under|<|less than) ?[0-9]+' "$RANGER_SKILL" || return 1
    ! grep -qiE 'scoring (below|under)' "$RANGER_AGENT" "$RANGER_SKILL" || return 1
    for f in "$RANGER_AGENT" "$RANGER_SKILL"; do
        for pat in "${pats[@]}"; do
            ! grep -qiE -- "$pat" "$f" || { echo "positively phrased cut in $f: $pat"; return 1; }
        done
    done
    for sample in 'Report only issues scoring 80 or above.' 'Keep findings that clear 80.' \
        'Only findings with confidence >= 80 are reported.'; do
        local hit=0
        for pat in "${pats[@]}"; do
            if grep -qiE -- "$pat" <<<"$sample"; then hit=1; fi
        done
        [ "$hit" -eq 1 ] || { echo "pattern set misses: $sample"; return 1; }
    done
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
        'Gap pass' 'This runs once' 'Not reviewed:' 'ran its angle over a file' \
        'its return ends with the sentinel'; do
        grep -qF -- "$p" <<<"$s" || { echo "missing: $p"; return 1; }
    done
    grep -qF 'never READY while a changed source file is under `Read in part` or `Not read`' "$RANGER_AGENT"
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

@test "an angle that did not run is listed, blocks READY and is offered for relaunch" {
    local s3 s p
    s="$(_launch_section)"
    for p in '`Angles not run:`' 'the files its finder did not run over' \
        '`correctness` is never listed here'; do
        grep -qF -- "$p" <<<"$s" || { echo "missing: $p"; return 1; }
    done
    s3="$(_step3_section)"
    for p in 'angles 7/7' 'The `a` (approve) option is offered on the READY row only' \
        '-> r    = Relaunch finders for what is still open' 'An autonomous caller is not asked'; do
        grep -qF -- "$p" <<<"$s3" || { echo "missing in step 3: $p"; return 1; }
    done
    grep -qF 'an angle is listed under `Angles not run:`' "$RANGER_AGENT"
}

@test "a finder return is classified by the turn-cap protocol before it is called failed" {
    local s ret p
    s="$(_launch_section)"
    for p in '~/.claude/_shared/agent-turn-cap-warning.md' 'harness turn-limit note' \
        'suspected truncation' 'Do not resume or relaunch it' '`<<task-complete>>`' \
        'they replace the halt, the banner and the wait for the user' \
        "within that document's continuation budget" 'record that as the reason'; do
        grep -qF -- "$p" <<<"$s" || { echo "missing in skill: $p"; return 1; }
    done
    ret="$(sed -n '/^### What a finder returns/,/^## Confidence-Based Filtering/p' "$RANGER_AGENT")"
    grep -qF '<<task-complete>>' <<<"$ret" || return 1
    ! grep -qF 'and nothing else' <<<"$ret"
}

@test "set-aside files get a hand-edit check that a read-only finder can answer from the diff" {
    local s conv p
    s="$(_launch_section)"
    for p in 'Set aside: <path (kind)' 'checks each for a hand edit'; do
        grep -qF -- "$p" <<<"$s" || { echo "missing in skill: $p"; return 1; }
    done
    conv="$(sed -n '/^7\. \*\*`conventions`/,/^### What a finder returns/p' "$RANGER_AGENT")"
    for p in 'Set aside:' 'did its source, manifest or version file change alongside it' \
        'Do not re-run a generator' 'A binary or image file gets no question' \
        'reported under the Escalation rule'; do
        grep -qF -- "$p" <<<"$conv" || { echo "missing in agent: $p"; return 1; }
    done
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

@test "the fallback and single-pass paths keep one coverage ledger and run no gap pass" {
    local s p
    s="$(_launch_section)"
    for p in "Keep your own coverage ledger in the agent file's three-part form" \
        'there is one ledger' 'is skipped on the single-pass shape and the fallback path'; do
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

@test "the more-than-half-failed stop counts the first pass across its waves, not the gap pass or a relaunch" {
    local s p
    s="$(_launch_section | tr '\n' ' ' | tr -s ' ')"
    for p in 'in all their waves' \
        'count the first-pass finders returned so far that ran over none of their files' \
        'The gap pass and a relaunch from the gate are not part of it'; do
        grep -qF -- "$p" <<<"$s" || { echo "missing: $p"; return 1; }
    done
    ! grep -qF 'finders of a first-pass wave' <<<"$s"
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

@test "posting is offered only for a single-pass review, and the File groups line is a map, not a fence" {
    local launched p
    grep -qF 'Offer to post comments on the author'"'"'s behalf** in a single-pass review only' "$RANGER_AGENT" || return 1
    launched="$(sed -n '/^### How you are launched/,/^### 1a\./p' "$RANGER_AGENT" | tr '\n' ' ' | tr -s ' ')"
    for p in '`File groups:`' 'It is not a fence: you review every file in every group from your angle' \
        'makes the rest of the diff another finder'"'"'s' 'read those files only to follow a caller or callee'; do
        grep -qF -- "$p" <<<"$launched" || { echo "missing in agent: $p"; return 1; }
    done
    ! grep -qF 'Other groups' "$RANGER_AGENT" || return 1
    ! grep -qF 'Other groups' "$RANGER_SKILL" || return 1
    grep -qF 'File groups: <group name' <<<"$(_launch_section)"
}

@test "set-aside files have their own line and never stand under Not reviewed" {
    local s s3 p
    s="$(_launch_section)"
    for p in 'they never appear under `Not reviewed:`' 'is a **changed source file**' \
        'Size by the changed source files only' \
        'generated, vendored, lock, snapshot, binary and image files'; do
        grep -qF -- "$p" <<<"$s" || { echo "missing in launch: $p"; return 1; }
    done
    s3="$(_step3_section)"
    for p in 'Set aside: 3 files' 'is never an entry in `Not reviewed:`'; do
        grep -qF -- "$p" <<<"$s3" || { echo "missing in step 3: $p"; return 1; }
    done
    ! grep -qF 'Not reviewed: generated' "$RANGER_SKILL" || return 1
    ! grep -qF 'Not reviewed: generated' "$RANGER_AGENT" || return 1
    grep -qF 'generated, vendored, lock, snapshot, binary and image files' "$RANGER_AGENT" || return 1
    ! grep -qF 'generated, vendored, lock and snapshot files' <<<"$s" || return 1
    ! grep -qF 'generated, vendored, lock and snapshot files' "$RANGER_AGENT"
}

@test "a finder that cannot proceed says so and omits the sentinel" {
    local ret a b c p
    ret="$(sed -n '/^### What a finder returns/,/^## Confidence-Based Filtering/p' "$RANGER_AGENT" | tr '\n' ' ' | tr -s ' ')"
    for p in 'Cannot proceed:' 'do **not** emit the sentinel' \
        'list them under `Not read` with the reason and emit the sentinel'; do
        grep -qF -- "$p" <<<"$ret" || { echo "missing in agent: $p"; return 1; }
    done
    grep -qF 'has a line starting `Cannot proceed:`' "$RANGER_SKILL" || return 1
    a="$(_line_of 'has a line starting `Cannot proceed:`' <(_launch_section))"
    b="$(_line_of 'carries the harness turn-limit note' <(_launch_section))"
    c="$(_line_of 'ends with `<<task-complete>>`' <(_launch_section))"
    [ -n "$a" ] && [ -n "$b" ] && [ -n "$c" ] || return 1
    [ "$a" -lt "$b" ] && [ "$b" -lt "$c" ] || return 1
    ! grep -qF 'surface the error and stop, and list the files you could not read' "$RANGER_AGENT"
}

@test "candidates of an unfinished finder are kept and its ledger is not" {
    local s p
    s="$(_flat <(_launch_section))"
    for p in 'marked `finder did not finish`' 'Its ledger is not.' \
        "This is the one rule of that document's that a finder's output does not follow"; do
        grep -qF -- "$p" <<<"$s" || { echo "missing: $p"; return 1; }
    done
}

@test "the truncation metric is core-only" {
    local s core rest p
    s="$(_launch_section)"
    core="$(awk '/^<!-- BEGIN CORE-ONLY -->$/{f=1;next} /^<!-- END CORE-ONLY -->$/{f=0;next} f' <<<"$s")"
    rest="$(awk '/^<!-- BEGIN CORE-ONLY -->$/{f=1;next} /^<!-- END CORE-ONLY -->$/{f=0;next} !f' <<<"$s")"
    [ -n "$core" ] || return 1
    for p in 'agent_truncated' 'completed_after_continuation' '`skipped`'; do
        grep -qF -- "$p" <<<"$core" || { echo "missing in core block: $p"; return 1; }
    done
    ! grep -qF 'agent_truncated' <<<"$rest" || return 1
    ! grep -qF 'metrics-emit' <<<"$rest"
}

@test "a gate relaunch re-enters at classification and its candidates pass the skeptic before the verdict is rebuilt" {
    local s p a b c d
    s="$(_step3_section)"
    for p in 'Classify the returns by the Step 2.3 table' 'No gap pass and no first-pass stop apply' \
        'then Steps 2b, 2c and 2d' \
        'Rebuild the coverage lines, the open lists, the report and the verdict' \
        "each relaunch is the user's choice"; do
        grep -qF -- "$p" <<<"$s" || { echo "missing: $p"; return 1; }
    done
    a="$(_ln '1. Launch as in 2.2' "$s")"
    b="$(_ln '2. Classify the returns' "$s")"
    c="$(_ln '3. Send the new candidates through 2.4' "$s")"
    d="$(_ln '4. Rebuild the coverage lines' "$s")"
    [ -n "$a" ] && [ -n "$b" ] && [ -n "$c" ] && [ -n "$d" ] || return 1
    [ "$a" -lt "$b" ] && [ "$b" -lt "$c" ] && [ "$c" -lt "$d" ]
}

@test "the verdict table is the one place that stops READY, in order" {
    local s r1 r2 r3 r4 r5
    s="$(_step3_section)"
    grep -qF 'This table is the only place that says what stops a READY verdict' <<<"$s" || return 1
    r1="$(_ln '| BLOCKED |' "$s")"
    r2="$(_ln '| NEEDS CHANGES |' "$s")"
    r3="$(_ln '| INCOMPLETE |' "$s")"
    r4="$(_ln '| DELTA ONLY |' "$s")"
    r5="$(_ln '| READY |' "$s")"
    [ -n "$r1" ] && [ -n "$r2" ] && [ -n "$r3" ] && [ -n "$r4" ] && [ -n "$r5" ] || return 1
    [ "$r1" -lt "$r2" ] && [ "$r2" -lt "$r3" ] && [ "$r3" -lt "$r4" ] && [ "$r4" -lt "$r5" ] || return 1
    ! grep -qF 'cannot be READY' "$RANGER_SKILL" || return 1
    grep -qF 'READY / NEEDS CHANGES / BLOCKED / DELTA ONLY / INCOMPLETE' "$RANGER_AGENT"
}

@test "INCOMPLETE and DELTA ONLY are never posted, and their suggestions post with no body" {
    local p
    for p in 'Their Suggestions can still be posted' 'no `body`'; do
        grep -qF -- "$p" <<<"$(_step3_section | tr '\n' ' ' | tr -s ' ')" || { echo "missing in step 3: $p"; return 1; }
    done
    grep -qF 'Its Suggestions can still be posted, with no review body (Step 3)' <<<"$(_step1_section | tr '\n' ' ' | tr -s ' ')" || return 1
    grep -qF 'post the comments with no review body' <<<"$(_step4_section | tr '\n' ' ' | tr -s ' ')" || return 1
    grep -qF '`INCOMPLETE` is never posted either' <<<"$(_flat "$RANGER_AGENT")"
}

@test "requirements coverage is never skipped silently and its findings reach the skeptic" {
    local p
    for p in 'the orchestrator does the analysis itself by the same instructions' \
        'run by the orchestrator' 'never skipped silently'; do
        grep -qF -- "$p" <<<"$(_step2a_section | tr '\n' ' ' | tr -s ' ')" || { echo "missing in 2a: $p"; return 1; }
    done
    grep -qF 'Work Requirements Coverage (Step 2a) yourself as well' <<<"$(_flat <(_launch_section))" || return 1
    grep -qF 'Requirements Coverage findings (Step 2a)' <<<"$(_flat <(_launch_section))" || return 1
    grep -qF 'from the finders or from Requirements Coverage' <<<"$(_skeptic_section)"
}

@test "a regenerated file is not an escalation, and a delta review sizes its own range" {
    local p
    for p in 'edits generated or auto-managed code by hand' \
        'A file regenerated by its tool alongside its source is not a finding'; do
        grep -qF -- "$p" <<<"$(_flat "$RANGER_AGENT")" || { echo "missing in agent: $p"; return 1; }
    done
    grep -qF 'git diff --numstat <old-sha> <head-sha>' <<<"$(_launch_section)"
}

@test "scout is unchanged: it keeps its own analysis and scoring" {
    grep -qF 'Filter out any issue scoring below 80' "$SCOUT_AGENT"
}
