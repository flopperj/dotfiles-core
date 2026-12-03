#!/usr/bin/env bats
# Wording and structure pins for Ranger's finder fan-out: the skill launches
# one finder per angle, finders report unfiltered candidates with a coverage
# ledger, unread files block a READY verdict, and a delta review cannot stand
# in for a full one. No model runs here; these keep a rewrite from quietly
# putting the fan-out back inside the agent or restoring a confidence cut.
#
# The cut detector reads the two Ranger files, which include the spliced
# shared blocks, and not Scout's files or the fragment sources. It is a guard
# against the wordings in its must-catch list, joined across soft wraps and
# blockquotes, and is not a proof that no cut exists: a cut phrased another
# way passes it, numbers included ("Report findings at 80+ only."), and so
# does a number wrapped onto a line that starts with a backtick or reads as a
# list item.
#
# Run with: bats tests/reviewer-finders.bats

setup() {
    DOTFILES_DIR="$(realpath "$BATS_TEST_DIRNAME/..")"
    export DOTFILES_DIR
    RANGER_SKILL="$DOTFILES_DIR/.claude/skills/ranger-reviewer/SKILL.md"
    RANGER_AGENT="$DOTFILES_DIR/.claude/agents/ranger-reviewer.md"
    SCOUT_AGENT="$DOTFILES_DIR/.claude/agents/scout-reviewer.md"
    SCOUT_SKILL="$DOTFILES_DIR/.claude/skills/scout-reviewer/SKILL.md"
    AUDITOR_SKILL="$DOTFILES_DIR/.claude/skills/code-auditor/SKILL.md"
    HEURISTICS="$DOTFILES_DIR/.claude/skills/code-auditor/references/review-heuristics.md"
    WORKFLOW="$DOTFILES_DIR/.claude/workflows/code-auditor-score.js"
    CYRUS_SKILL="$DOTFILES_DIR/.claude/skills/cyrus-tdd-engineer/SKILL.md"
    SWARM_SKILL="$DOTFILES_DIR/.claude/skills/ticket-swarm/SKILL.md"
    RETRO_SKILL="$DOTFILES_DIR/.claude/skills/swarm-retro/SKILL.md"
    RANGER_SEED="$DOTFILES_DIR/.claude/agent-memory-seeds/ranger-reviewer/MEMORY.md"
    SCOUT_SEED="$DOTFILES_DIR/.claude/agent-memory-seeds/scout-reviewer/MEMORY.md"
    TIERS="$DOTFILES_DIR/.claude/_shared/model-tiers.md"
    WAVES="$DOTFILES_DIR/.claude/workflows/team-lead-waves.js"
    TEAM_LEAD_SKILL="$DOTFILES_DIR/.claude/skills/team-lead/SKILL.md"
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

_paragraphs() {
    awk '
        function flush() { if (buf != "") print buf; buf = "" }
        /^[[:space:]]*$/ { flush(); infence = 0; next }
        /^[[:space:]]*```/ { flush(); infence = !infence; next }
        infence { buf = (buf == "" ? $0 : buf " " $0); next }
        /^[[:space:]]*>/ {
            line = $0; sub(/^[[:space:]]*>[[:space:]]?/, "", line)
            if (line ~ /^[[:space:]]*$/) { flush(); next }
            if (!inquote) flush()
            inquote = 1
            buf = (buf == "" ? line : buf " " line); next
        }
        { if (inquote) { flush(); inquote = 0 } }
        /^[[:space:]]*([-*] |\||#|[0-9]+\. )/ { flush() }
        { buf = (buf == "" ? $0 : buf " " $0) }
        END { flush() }
    ' "$@"
}

_cut_sentences() {
    _paragraphs "$@" | awk '{ gsub(/[.!?][*_`)]* /, "&\n"); print }'
}

_cut_hits() {
    local CMP NOUN ACT LOW sentences
    CMP='(below|under|less than|fewer than|<=?|>=|≥|at least|at or above|above|over|exceed(s|ing)?|clear(s|ing)?|reach(es|ing)?|meet(s|ing)?|scor(e|es|ed|ing)|rated?) ?(0?\.[5-9][0-9]?|[0-9]{2,3}|seventy|eighty|ninety)([^0-9,]|$)|[0-9]{2,3} ?(\+|or (above|higher|more|over|below|lower|less)|and (above|up|over|below|under)|floor|cut-?off|threshold|minimum)|(floor|cut-?off|threshold|minimum) (of |at )?[0-9]{2,3}'
    NOUN='(finding|candidate|issue)s?'
    ACT='(keep|kept|retain|surviv|drop|discard|filter|exclud|remov|omit|skip|ignor|suppress|only (the |those |such )?(finding|candidate|issue)s?|(report|keep|show|draft|post)(s|ed)? only|not (be )?(reported|shown|drafted|kept|included)|to be (reported|kept|shown|drafted|posted))'
    LOW='(drop|discard|filter|exclud|remov|omit|skip|ignor|suppress)[^.]*low(er)?[- ]confidence'
    sentences="$(_cut_sentences "$@")"
    { grep -iE -- "$CMP" <<<"$sentences" | grep -iE -- "$NOUN" | grep -iE -- "$ACT"; grep -iE -- "$LOW" <<<"$sentences"; } || true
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
    local f sample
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
        if _cut_hits "$f" | grep -q .; then
            echo "confidence cut in $f:"
            _cut_hits "$f"
            return 1
        fi
    done
    for sample in 'Skip findings scored below 80.' 'Ignore any finding with confidence under 80.' \
        'Findings with confidence below 80 are not reported.' 'Suppress candidates rated less than 80.' \
        'Report only issues scoring 80 or above.' 'Keep findings that clear 80.' \
        'Only findings with confidence >= 80 are reported.' 'Filter out any issue scoring below 80.' \
        'Drop any finding with a confidence of 80 or less.' 'A finding must score 80 to be reported.' \
        'Findings under the 80 floor are dropped.' 'Discard findings rated below eighty.' \
        'Keep only findings with confidence above 0.8.' 'Drop low-confidence findings.'; do
        _cut_hits <<<"$sample" | grep -q . || { echo "cut detector misses: $sample"; return 1; }
    done
    _cut_hits <<<"$(printf 'Drop every finding scored\nbelow 80 before the gate.\n')" | grep -q . || { echo "cut detector misses a wrapped cut"; return 1; }
    _cut_hits <<<"$(printf '> Drop every finding scored\n> below 80 before the gate.\n')" | grep -q . || { echo "cut detector misses a cut wrapped inside a blockquote"; return 1; }
    for sample in 'Report a loop whose call count exceeds 100 at realistic volume.' \
        'Report a timeout that exceeds 30 seconds.' \
        'GAP findings: confidence 90+ (the requirement exists).' \
        'With more than 100, keep the 100 most recent and say so.' \
        'With more than eight findings, split them into batches of at most eight.' \
        'No candidate is dropped for a low evidence level.' \
        'Above 24 in gated mode, ask before launching.' \
        'Skip findings in files of 10 lines or fewer.'; do
        ! _cut_hits <<<"$sample" | grep -q . || { echo "cut detector flags ordinary text: $sample"; return 1; }
    done
    [ "$(grep -c 'REVIEWER_BLOCK:' "$RANGER_SKILL")" -ge 6 ]
}

@test "finders report every candidate and nothing upstream of the skeptic drops one for uncertainty" {
    local s
    s="$(_launch_section)"
    grep -qF 'Do not filter your own candidates' "$RANGER_AGENT" || return 1
    grep -qF 'Rate severity by consequence, not by how sure you are' "$RANGER_AGENT" || return 1
    grep -qF 'Nothing else is removed here' <<<"$s" || return 1
    grep -qF 'keep the higher severity and the stronger evidence level (`ran` over `traced` over `inferred`)' <<<"$s" || return 1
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

@test "a large diff is split into file groups, the launch count is stated first, and a trivial diff runs single-pass" {
    local s p
    s="$(_launch_section)"
    for p in 'File groups' 'Every changed source file is in exactly one group' \
        '`correctness` and `breaking-inputs` once per group' 'Say the launch count before launching' \
        'waves of at most 16' 'asks before launching'; do
        grep -qF -- "$p" <<<"$s" || { echo "missing: $p"; return 1; }
    done
    grep -qF '| Trivial | at most 10 changed lines, 1–2 files, no security-sensitive path | one Ranger with no `Angle:` line (single-pass) |' <<<"$s"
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
        'If it did not, or the head has moved since, run the full pass' \
        'It is not posted as a `No blockers` verdict'; do
        grep -qF -- "$p" "$RANGER_SKILL" || { echo "missing: $p"; return 1; }
    done
    grep -qF 'READY / NEEDS CHANGES / BLOCKED / DELTA ONLY' "$RANGER_AGENT" || return 1
    grep -qF 'A delta review never reports READY' "$RANGER_AGENT" || return 1
    grep -qF 'A delta review is never READY, never the basis for the `a` (approve) option, and never the review that lets a draft be marked ready' <<<"$(_flat <(_step1_section))" || return 1
    grep -qF 'with no Blocker or Important finding it is `INCOMPLETE`' <<<"$(_flat "$RANGER_AGENT")"
}

@test "the auditor runs the reviewer skill in its own context and asks for a full pass at the ready gate" {
    local flat
    flat="$(_flat "$AUDITOR_SKILL")"
    grep -qF 'in this context, by invoking the skill, not by wrapping the skill in a subagent' <<<"$flat" || return 1
    grep -qF '`scope: full` when this audit gates a non-draft PR or a draft-to-ready' <<<"$flat"
}

@test "the gate shows coverage before the verdict" {
    local s cov menu example
    s="$(_step3_section)"
    cov="$(grep -nF 'Lead with the coverage line' <<<"$s" | head -n 1 | cut -d: -f1)"
    example="$(grep -nF 'Finders: 9 launched' <<<"$s" | head -n 1 | cut -d: -f1)"
    menu="$(grep -nF 'Review complete. What next?' <<<"$s" | head -n 1 | cut -d: -f1)"
    [ -n "$cov" ] && [ -n "$example" ] && [ -n "$menu" ] || return 1
    [ "$cov" -lt "$example" ] && [ "$example" -lt "$menu" ] || return 1
    grep -qF 'Lead with the coverage line, so the user sees how much of the diff was read before reading the verdict' <<<"$s" || return 1
    s="$(_flat <(printf '%s\n' "$s"))"
    grep -qF 'On the Set-aside only shape no angle ran over a file, so the line says `angles: none (no changed source file)` in place of a count' <<<"$s" || return 1
    grep -qF 'through the `conventions — hand-edit check` entry standing under' <<<"$s"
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
    for p in 'When the hold line carries an `open coverage` reason' \
        '`r` is offered while the hold line carries an `open coverage` reason'; do
        grep -qF -- "$p" <<<"$(_flat <(printf '%s\n' "$s3"))" || { echo "missing in step 3: $p"; return 1; }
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
    grep -qF '<<task-complete>>' <<<"$ret"
}

@test "set-aside files get a hand-edit check that a read-only finder can answer from the diff" {
    local s conv p
    s="$(_launch_section)"
    for p in 'Set aside: <path (kind)' 'runs the hand-edit check on the generated, vendored, lock and snapshot ones'; do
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
}

@test "the more-than-half-failed stop counts the first pass across its waves, not the gap pass or a relaunch" {
    local s p
    s="$(_launch_section | tr '\n' ' ' | tr -s ' ')"
    for p in 'in all their waves' \
        'count the first-pass finders returned so far that ran over none of their files' \
        'The gap pass and a relaunch from the gate are not part of it' \
        'More than half: launch nothing more and judge nothing' "take the verdict from Step 3's table"; do
        grep -qF -- "$p" <<<"$s" || { echo "missing: $p"; return 1; }
    done
}

@test "ranger reports no confidence scores; Scout's skill still does" {
    local step3
    ! grep -qF 'confidence-scored findings' "$RANGER_AGENT" || return 1
    ! grep -qF 'survives confidence filtering' "$RANGER_AGENT" || return 1
    ! grep -qF 'scores confidence' "$RANGER_SKILL" || return 1
    step3="$(_step3_section)"
    ! grep -qF 'included in the findings above with confidence scores' <<<"$step3" || return 1
    grep -qF 'included in the findings above with confidence scores' "$DOTFILES_DIR/.claude/skills/scout-reviewer/SKILL.md" || return 1
    grep -qF 'scores confidence' "$DOTFILES_DIR/.claude/skills/scout-reviewer/SKILL.md" || return 1
    grep -qF "The reviewer's confidence score (Scout) or evidence level (Ranger) is self-assessment" <<<"$(_flat "$AUDITOR_SKILL")"
}

@test "posting is offered only for a single-pass review, and the File groups line is a map, not a fence" {
    local launched p
    grep -qF 'Offer to post comments on the author'"'"'s behalf** in a single-pass review only' "$RANGER_AGENT" || return 1
    launched="$(sed -n '/^### How you are launched/,/^### 1a\./p' "$RANGER_AGENT" | tr '\n' ' ' | tr -s ' ')"
    for p in '`File groups:`' 'It is not a fence: you review every file in every group from your angle' \
        'makes the rest of the diff another finder'"'"'s' 'read those files only to follow a caller or callee'; do
        grep -qF -- "$p" <<<"$launched" || { echo "missing in agent: $p"; return 1; }
    done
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
    grep -qF 'generated, vendored, lock, snapshot, binary and image files' "$RANGER_AGENT"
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
    [ "$a" -lt "$b" ] && [ "$b" -lt "$c" ]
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
    for p in 'agent_truncated' 'completed_after_continuation' '`skipped`' \
        'no sentinel, no note and no `Cannot proceed:` line' 'are not cap hits and emit nothing'; do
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

@test "the verdict table pairs each condition with its verdict, in order" {
    local s r1 r2 r3 r4 r5 p
    s="$(_step3_section)"
    grep -qF 'No other sentence in this skill or in the agent file adds a row or a condition' <<<"$(_flat <(printf '%s\n' "$s"))" || return 1
    for p in '| a Blocker survived Steps 2b–2d | BLOCKED | `Blocked` |' \
        '| an Important finding survived | NEEDS CHANGES | `Needs changes` |' \
        '| `Not reviewed:` or `Angles not run:` has an entry | INCOMPLETE | not posted |' \
        '| the scope is delta (Step 1) | DELTA ONLY | not posted |' \
        '| none of these, and a full pass ran at the head sha (Step 1) | READY | `No blockers`, or `Approving` on `a` |'; do
        grep -qF -- "$p" <<<"$s" || { echo "missing row: $p"; return 1; }
    done
    r1="$(_ln '| BLOCKED |' "$s")"
    r2="$(_ln '| NEEDS CHANGES |' "$s")"
    r3="$(_ln '| INCOMPLETE |' "$s")"
    r4="$(_ln '| DELTA ONLY |' "$s")"
    r5="$(_ln '| READY |' "$s")"
    [ -n "$r1" ] && [ -n "$r2" ] && [ -n "$r3" ] && [ -n "$r4" ] && [ -n "$r5" ] || return 1
    [ "$r1" -lt "$r2" ] && [ "$r2" -lt "$r3" ] && [ "$r3" -lt "$r4" ] && [ "$r4" -lt "$r5" ] || return 1
    grep -qF 'The first row that applies sets Merge Readiness' <<<"$(_flat <(printf '%s\n' "$s"))" || return 1
    grep -qF 'READY / NEEDS CHANGES / BLOCKED / DELTA ONLY / INCOMPLETE' "$RANGER_AGENT"
}

@test "INCOMPLETE and DELTA ONLY are never posted, and their suggestions post with no body" {
    local p
    for p in 'Their Suggestions can still be posted' 'no `body`'; do
        grep -qF -- "$p" <<<"$(_step3_section | tr '\n' ' ' | tr -s ' ')" || { echo "missing in step 3: $p"; return 1; }
    done
    grep -qF 'Its Suggestions can still be posted, with no review body (Step 3)' <<<"$(_step1_section | tr '\n' ' ' | tr -s ' ')" || return 1
    grep -qF 'post the comments with no review body' <<<"$(_step4_section | tr '\n' ' ' | tr -s ' ')" || return 1
    grep -qF '`INCOMPLETE` is never posted either' <<<"$(_flat "$RANGER_AGENT")" || return 1
    grep -qF 'post its Suggestions as a pending review with the inline comments and no `body`' <<<"$(_flat "$RANGER_AGENT")"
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
        'A file regenerated by its tool alongside its source is not a finding' \
        'Neither is one the hand-edit check could not settle'; do
        grep -qF -- "$p" <<<"$(_flat "$RANGER_AGENT")" || { echo "missing in agent: $p"; return 1; }
    done
    grep -qF 'git diff --numstat <old-sha> <head-sha>' <<<"$(_launch_section)"
}

@test "an unfinished review carries a hold line that a blocker-count reader cannot take for clean" {
    local s p h ready r line flat
    s="$(_step3_section)"
    flat="$(_flat <(printf '%s\n' "$s"))"
    for p in '- [review-incomplete] Not a finding. This review does not stand for the whole change at <short-sha>. A review can clear: <reasons, or `nothing`>. Only a person can clear: <reasons, or `nothing`>.' \
        '| `open coverage: <the entries>` | `Not reviewed:` or `Angles not run:` has an entry that is not for a file too large for one finder | a review can clear |' \
        '| `delta scope <old-sha>..<head-sha>` | the scope is delta | a review can clear |' \
        '| `too large: <what>` | a single file whose finder carried the turn-limit note and had only that file (2.3), with every entry that file has under either list; or an autonomous run above the launch limit (2.1), written as its launch count | only a person can clear |' \
        'an autonomous caller holds on it' \
        'A reason only a person can clear does not stop READY by itself: the verdict sentence names the files' \
        '| `unaccounted: <files>` | the hand-edit check left a set-aside file `not settled` | only a person can clear |' \
        '| `binary: <files>` | a binary file this PR adds or changes is not an image (2.1), whatever else the PR changes | only a person can clear |' \
        'It is `person` only when `A review can clear:` says `nothing`' \
        'A line with reasons under both is `review`, never `person`' \
        'does not move the verdict row' 'is not sent to the skeptic' \
        'A reason only a person can clear does not stop READY by itself' \
        'It is not a Blocker in the table above' 'is never posted' 'never hands it to the implementer' \
        'It is `review` when anything stands under `A review can clear`' \
        'starts with this line, in every mode, whenever a reason in the table below applies'; do
        grep -qF -- "$p" <<<"$flat" || { echo "missing in step 3: $p"; return 1; }
    done
    line="$(grep '^- \[review-incomplete\] Not a finding\.' <<<"$s" | head -n 1)"
    [ -n "$line" ] || return 1
    [ "$(grep -c 'review-incomplete\] Not a finding' "$RANGER_SKILL")" -eq 1 ] || return 1
    [ "$(grep -c 'review-incomplete\] Not a finding' "$RANGER_AGENT")" -eq 1 ] || return 1
    grep -qF -- "$line" <<<"$(_flat "$RANGER_AGENT")" || { echo "hold line differs between skill and agent"; return 1; }
    grep -qF 'a caller that reads only the blocker list' <<<"$(_flat "$RANGER_AGENT")" || return 1
    h="$(_ln '- [review-incomplete] Not a finding.' "$s")"
    ready="$(_ln '| READY |' "$s")"
    r="$(_ln '-> r ' "$s")"
    [ -n "$h" ] && [ -n "$ready" ] && [ -n "$r" ] || return 1
    [ "$h" -gt "$ready" ] && [ "$h" -lt "$r" ]
}

@test "a stopped first pass ends in the verdict table and offers no relaunch" {
    local p
    for p in 'the first pass was not stopped (Step 2.3)' 'After a stopped first pass no relaunch is offered'; do
        grep -qF -- "$p" <<<"$(_flat <(_step3_section))" || { echo "missing in step 3: $p"; return 1; }
    done
    grep -qF 'put every changed source file under `Not reviewed:`' <<<"$(_flat <(_launch_section))"
}

@test "a PR with no changed source file has its own shape" {
    local s flat p a b
    s="$(_launch_section)"
    flat="$(_flat <(printf '%s\n' "$s"))"
    for p in '| Set-aside only | no changed source file |' 'Files: none' 'pick the first shape that applies' \
        'the hand-edit check is the whole review' '`conventions — hand-edit check — <reason>`' \
        '"whole diff", or "none"' \
        'none when every set-aside file is binary or an image, which take no question' \
        'no gap pass runs'; do
        grep -qF -- "$p" <<<"$flat" || { echo "missing in launch: $p"; return 1; }
    done
    a="$(_ln '| Set-aside only |' "$s")"
    b="$(_ln '| Documentation-only |' "$s")"
    [ -n "$a" ] && [ -n "$b" ] && [ "$a" -lt "$b" ] || return 1
    for p in 'When a generated, vendored, lock or snapshot file was set aside, a `conventions` finder whose ledger is not used' \
        'A set-aside binary or image file asks for no section: with only those set aside, a return without one is complete'; do
        grep -qF -- "$p" <<<"$flat" || { echo "missing in launch: $p"; return 1; }
    done
    ! grep -qF 'When files were set aside' <<<"$flat" || return 1
    grep -qF '`Files: none` means only set-aside files changed' <<<"$(_flat "$RANGER_AGENT")"
}

@test "a hand edit needs evidence in the diff, and what the diff cannot settle is named, not reported" {
    local agent s3 p
    agent="$(_flat "$RANGER_AGENT")"
    for p in '**Not settled**' 'Not a finding and not a candidate' \
        'a version changed while its checksum or integrity value did not' '### Hand-edit check'; do
        grep -qF -- "$p" <<<"$agent" || { echo "missing in agent: $p"; return 1; }
    done
    s3="$(_flat <(_step3_section))"
    for p in '1 not settled' 'never says `clean`' 'moves no verdict row' 'puts the hold line on the report' \
        'A `hand edit` finding that Steps 2b–2d drop leaves its file `not settled`'; do
        grep -qF -- "$p" <<<"$s3" || { echo "missing in step 3: $p"; return 1; }
    done
    grep -qF 'is a reason only a person can clear (Step 3 § Hold line)' <<<"$(_flat <(_launch_section))" || return 1
    for p in 'Three changes in a lock file are `not settled` even beside a manifest change, because a manifest does not explain them: an entry whose source (registry host or URL) differs from the file'"'"'s other entries, unless a manifest or registry configuration file in this PR names that source; a source every entry shares that the base version'"'"'s entries did not all share, unless a manifest or registry configuration file, in this PR or at the base, names it (a lock file with no base version has nothing to compare, so this one does not apply to it, and its hand-edit line says the source was not compared); and an integrity or checksum value that changed while its version did not' \
        'only, when a generated, vendored, lock or snapshot file was set aside'; do
        grep -qF -- "$p" <<<"$agent" || { echo "missing in agent: $p"; return 1; }
    done
}

@test "the run's mode is read from what the caller passes, and is autonomous when unclear" {
    local p s
    s="$(_flat <(_step1_section))"
    for p in 'Which mode this run is in' 'or when this skill is running inside a sub-agent' \
        'When neither is clear, treat the run as autonomous'; do
        grep -qF -- "$p" <<<"$s" || { echo "missing in step 1: $p"; return 1; }
    done
}

@test "declining a large launch ends the review with no report" {
    local p s
    s="$(_flat <(_launch_section))"
    for p in 'If the user says no, launch nothing and end the review there' 'No report and no verdict follow'; do
        grep -qF -- "$p" <<<"$s" || { echo "missing: $p"; return 1; }
    done
}

@test "an unattended run above the launch limit launches nothing and returns no verdict" {
    local p s
    s="$(_flat <(_launch_section))"
    for p in 'Above 24, a gated run asks before launching and an autonomous run does not launch' \
        'No review ran: <N> finder launches is above the limit for an unattended review' \
        'It carries no Merge Readiness line' \
        '| autonomous | above 24 | nothing launches; sentence + hold line, class `person`; no verdict |'; do
        grep -qF -- "$p" <<<"$s" || { echo "missing: $p"; return 1; }
    done
    for p in '| either | at most 24 | launch (waves of 16) |' \
        '| gated | above 24, user says no | nothing launches; no report, no verdict |'; do
        grep -qF -- "$p" <<<"$(_launch_section)" || { echo "missing row: $p"; return 1; }
    done
}

@test "a file that looks irrelevant is read, not parked under Not read" {
    local agent p
    agent="$(_flat "$RANGER_AGENT")"
    for p in 'the ones that look irrelevant to it included' 'never for one you judged irrelevant'; do
        grep -qF -- "$p" <<<"$agent" || { echo "missing in agent: $p"; return 1; }
    done
}

@test "scout keeps its numeric cut" {
    grep -qF 'Filter out any issue scoring below 80' "$SCOUT_AGENT"
}

@test "a Markdown or text file that an agent or tool loads is source, and documentation-only is defined once" {
    local p f scorer
    for p in '## Documentation-only changes' 'when an agent or a tool reads it as input' \
        '**Instruction and prompt files**' '**A comment-only change inside either kind**' \
        '**A comment a tool reads**' 'a comment in a code file that no tool reads' \
        'is not documentation-only, and is reviewed' 'Two more diffs are never documentation-only' \
        'one source file makes the diff reviewable' \
        'When unclear, review it' 'never from file names or extensions alone' \
        'A generated, vendored, lock, snapshot, binary or image file is not prose'; do
        grep -qF -- "$p" <<<"$(_flat "$HEURISTICS")" || { echo "missing in heuristics: $p"; return 1; }
    done
    for f in "$AUDITOR_SKILL" "$SCOUT_AGENT" "$RANGER_AGENT" "$RANGER_SKILL" "$WORKFLOW"; do
        ! grep -qF '*.md, *.txt' <<<"$(_flat "$f")" || { echo "glob definition in $f"; return 1; }
    done
    for f in "$AUDITOR_SKILL" "$SCOUT_AGENT" "$RANGER_AGENT" "$RANGER_SKILL"; do
        grep -qF '§ Documentation-only changes' <<<"$(_flat "$f")" || { echo "no pointer in $f"; return 1; }
    done
    p='take the reviewer from the `band` and `composite` the workflow returned, by its band rule (`ranger` when `band` is High, or in autonomous mode when `composite` is 65-74; otherwise `scout`)'
    grep -qF -- "$p" <<<"$(_flat "$AUDITOR_SKILL")" || return 1
    for p in 'never turns a `scout` or `ranger` recommendation into `none`' 'search once for a reader'; do
        grep -qF -- "$p" <<<"$(_flat "$AUDITOR_SKILL")" || { echo "missing in auditor: $p"; return 1; }
    done
    grep -qF 'Documentation-only overridden: <path> is not documentation' <<<"$(_flat "$AUDITOR_SKILL")" || return 1
    scorer='only if every changed line is prose that nothing executes, loads or parses (a guide, a changelog, a licence, a comment in a code file that no tool reads). Never for a diff that touches an instruction or prompt file (agent, skill, rule, command or prompt definitions; files under .claude/, .cursor/, agents/, skills/, commands/, rules/ or prompts/; .github/ instruction and prompt files; CLAUDE.md, AGENTS.md, SKILL.md, llms.txt), a Markdown or text file that a script, test or tool reads, a comment inside either, a comment a tool reads (a lint or type-check suppression, a build tag, a shebang, a doctest, a directive), a deleted or commented-out code line, a generated, vendored, lock, snapshot, binary or image file, or text addressed to a reviewer or an AI. Decide from the changed lines, not from file names. When unclear, do not emit it.'
    grep -qF -- "$scorer" "$WORKFLOW" || { echo "scorer prompt line differs"; return 1; }
    for p in 'Neither is a code line the diff deletes or comments out: removing or disabling code changes behaviour' \
        '**A comment a tool reads**: a lint or type-check suppression, a build tag, a shebang, a doctest, a directive. It changes what a tool does, so it is code, in any file.' \
        '**Files a program parses**: a Markdown or text file that a script, a test, a build or a generator reads for more than display'; do
        grep -qF -- "$p" <<<"$(_flat "$HEURISTICS")" || { echo "missing in heuristics: $p"; return 1; }
    done
    grep -qF 'is not): skip the review and report' <<<"$(_flat "$SCOUT_AGENT")"
}

@test "a set-aside file is recognised from the repository's own evidence, never from its path" {
    local s p
    s="$(_flat <(_launch_section))"
    for p in 'Recognising a set-aside file' 'A path proves nothing' 'read at the base sha' \
        'a file this PR adds, unless it is binary, an image, or a lock file by the rule above' \
        'a file whose only evidence this PR itself adds or changes' \
        'Three kinds of file are **changed source files** whatever their path, and are read line by line: a file this PR adds' \
        'The lock-file exception is the more specific rule and wins' \
        'Every other binary file (an executable, an archive, a compiled artifact, a font, a document, one whose type cannot be told' \
        'It is an **image** only when its name and its content both say so' \
        'one whose type cannot be told or whose content cannot be read there) has the kind `binary`' \
        'A binary file this PR deletes also has the kind `binary` and gives no hold reason' \
        'When unclear, the file is a source file' \
        '`.avif`) and an `image/` content type read at the head sha' \
        'only on evidence the repository held before this PR, read at the base sha: a generated-file header in the file'"'"'s base version' \
        'An SVG is text, so it is a source file'; do
        grep -qF -- "$p" <<<"$s" || { echo "missing: $p"; return 1; }
    done
    grep -qF "apply the skill's Step 2.1 § Recognising a set-aside file yourself" <<<"$(_flat "$RANGER_AGENT")"
}

@test "a documentation-only diff is prose and nothing else, and is outside the coverage rules" {
    local s p
    s="$(_launch_section)"
    for p in '| Documentation-only | the whole diff is documentation-only by' \
        '| none — report "Documentation-only change — no code review needed" |'; do
        grep -qF -- "$p" <<<"$s" || { echo "missing row text: $p"; return 1; }
    done
    for p in 'prose and nothing else, so no file was set aside' 'are outside Step 2.3' \
        'there is no verdict, no hold line and no gate' 'with or without ticket context' \
        'Requirements coverage for a documentation-only diff is out of scope'; do
        grep -qF -- "$p" <<<"$(_flat <(printf '%s\n' "$s"))" || { echo "missing: $p"; return 1; }
    done
    ! grep -qF 'Documentation:' <<<"$s" || return 1
    ! grep -qF 'prose was not reviewed' <<<"$s" || return 1
    grep -qF '`Files: none` means only set-aside files changed' <<<"$(_flat "$RANGER_AGENT")"
}

@test "unexplained logic and a missing answer are not settled" {
    local agent s p f
    agent="$(_flat "$RANGER_AGENT")"
    for p in 'logic added to a generated or vendored file that no source change explains' \
        'A file you give no line is read as `not settled`' 'explains every part of the change' \
        'The answer is one per file and is a judgment from the diff alone'; do
        grep -qF -- "$p" <<<"$agent" || { echo "missing in agent: $p"; return 1; }
    done
    s="$(_flat <(_launch_section))"
    grep -qF 'that file is `not settled`: a missing answer is never read as accounted for' <<<"$s" || return 1
    for f in "$RANGER_SKILL" "$RANGER_AGENT"; do
        ! grep -qiF 'reads as source' "$f" || { echo "removed answer in $f"; return 1; }
        ! grep -qF '`not asked`' "$f" || { echo "removed answer in $f"; return 1; }
    done
    ! grep -qF '| not asked' "$RANGER_AGENT" || return 1
    ! grep -qF '· 1 not asked' "$RANGER_SKILL"
}

@test "the approve path checks the verdict row" {
    grep -qF "act on \`a\` only when Step 3's table gives READY at the current head sha" <<<"$(_flat <(_step4_section))" || return 1
    grep -qF 'Leave the `a` line out of the menu unless Merge Readiness is READY' <<<"$(_flat <(_step3_section))"
}

@test "a single-pass Ranger launched by the skill returns its report and asks nothing" {
    grep -qF 'Ask nothing and post nothing: the orchestrator owns the gate' <<<"$(_flat <(_launch_section))" || return 1
    grep -qF 'return the report, the ledger and the sentinel, and ask nothing' <<<"$(_flat "$RANGER_AGENT")" || return 1
    grep -qF 'that a user launched directly' <<<"$(_flat "$RANGER_AGENT")"
}

@test "the gap pass splits a capped finder's files and names a file it cannot split" {
    grep -qF 'split them into two groups' <<<"$(_flat <(_launch_section))" || return 1
    grep -qF '`one file, larger than one finder can read`' <<<"$(_flat <(_launch_section))" || return 1
    grep -qF 'A single file is never split: one whose finder carried the turn-limit note and had only that file stays under `Not reviewed:`' <<<"$(_flat <(_launch_section))" || return 1
    grep -qF 'a one-file finder that failed any other way (an error, a timeout) is in the gap pass like any other uncovered file, and if it is still not covered its file counts as `open coverage`, not `too large`. A one-file finder that ends with the sentinel and lists its file as read in part is treated the same way: the file stays under `Not reviewed:` with that reason' <<<"$(_flat <(_launch_section))" || return 1
    grep -qF 'A single file is not split: one whose finder carried the turn-limit note and had only that file is not relaunched' <<<"$(_flat <(_step3_section))" || return 1
    grep -qF 'A one-file finder that failed any other way is relaunched like any open entry' <<<"$(_flat <(_step3_section))" || return 1
    ! grep -qF 'could not read alone' "$RANGER_SKILL" || return 1
    ! grep -qF 'could not finish alone' "$RANGER_SKILL"
}

@test "only a user's own launch skips a documentation-only diff; a finder the skill launched never does" {
    local agent
    agent="$(_flat "$RANGER_AGENT")"
    grep -qF -- '- **Documentation-only diff**: in a launch that came straight from a user, when every changed line is documentation-only prose' <<<"$agent" || return 1
    grep -qF 'A finder launched by the skill never skips, whether or not its launch has an `Angle:` line: the skill has already made this call, so it reviews its files and returns its ledger and the sentinel' <<<"$agent"
}

@test "the changed-file list is checked against the PR's changed-file count" {
    local s
    s="$(_flat <(_launch_section))"
    grep -qF 'gh pr view <n> --repo <host>/<o>/<r> --json files,changedFiles' <<<"$s" || return 1
    grep -qF 'On a full review, when `changedFiles` is larger than the number of files in that list, take the list from `gh api --hostname <host> --paginate repos/<o>/<r>/pulls/<n>/files` instead; if the two still differ, the review is unfinished, with the count of missing files named under `Not reviewed:` as open coverage' <<<"$s"
}

@test "requirements coverage launches alone when no finder does" {
    grep -qF 'or on its own when the shape launches no finder' <<<"$(_flat <(_step2a_section))" || return 1
    grep -qF '(Set-aside only with nothing to ask)' <<<"$(_flat <(_step2a_section))" || return 1
    grep -qF 'or the diff is documentation-only (2.1)' <<<"$(_flat <(_step2a_section))" || return 1
    ! grep -qiF 'documentation-only' <<<"$(_skeptic_section)"
}

@test "the classification table pairs each return with what happens to its ledger" {
    local s row
    s="$(_launch_section)"
    grep -qF '| has a line starting `Cannot proceed:` | Record the reason. Do not continue it. | not used |' <<<"$s" || return 1
    grep -qF '| ends with `<<task-complete>>` | Read its ledger. | used |' <<<"$s" || return 1
    row="$(grep -F '| carries the harness turn-limit note |' <<<"$s")"
    [ -n "$row" ] && [ "${row%| not used |}" != "$row" ] || return 1
    row="$(grep -F '| anything else:' <<<"$s")"
    [ -n "$row" ] && [ "${row%| not used |}" != "$row" ] || return 1
    grep -qF 'Do not resume or relaunch it: the only automatic relaunch is the gap pass, when it runs' <<<"$row"
}

@test "the reviewer seed asks for evidence levels, and Scout's still asks for confidence" {
    grep -qF 'evidence level' "$RANGER_SEED" || return 1
    ! grep -qF 'confidence level' "$RANGER_SEED" || return 1
    grep -qF 'confidence level' "$SCOUT_SEED"
}

@test "the swarm hand-off holds an unfinished review as unfinished" {
    local p
    for p in 'report `review_result: unfinished — <the entry'"'"'s two lists of reasons, word for word>`' \
        'do not take the entry as something to fix' \
        'report `review_result: unfinished — no review result`: a review that did not come back has not passed' \
        'review_result: passed | N issues found | unfinished — <reasons>'; do
        grep -qF -- "$p" <<<"$(_flat "$CYRUS_SKILL")" || { echo "missing in implementer skill: $p"; return 1; }
    done
    for p in 'held as unfinished' '`fix N` is not offered for it' \
        'never ranked above one whose review finished' 'or an unfinished review' \
        'the class is `person` only when the reasons say `A review can clear: nothing`, and `review` otherwise' \
        'For class `review` offer `recheck N`' 'for class `person` offer `accept N`' \
        'is class `review`, and `accept N` is never offered for it'; do
        grep -qF -- "$p" <<<"$(_flat "$SWARM_SKILL")" || { echo "missing in swarm skill: $p"; return 1; }
    done
    for p in 'A review that is unfinished by the next sentence has not passed, whatever else it says, and it does not change `status`' \
        'or its Merge Readiness is `INCOMPLETE` or `DELTA ONLY`, the review does not stand for the whole change' \
        '(the Merge Readiness word when there is no entry)' \
        'the value is still the unfinished one and its text starts with their count, `review_result: unfinished — N issues found; <the two lists>`' \
        'the issues are reported as blockers like any others: an unfinished review never hides them'; do
        grep -qF -- "$p" <<<"$(_flat "$CYRUS_SKILL")" || { echo "missing in implementer skill: $p"; return 1; }
    done
    for p in '2. If the reviewer passes (no blocking issue, and the review is not unfinished by item 4)' \
        '(its `review_result` names an issue count, or its blockers list is not empty)' \
        'or its Merge Readiness is `INCOMPLETE` or `DELTA ONLY`): the ticket is **held as unfinished**, whether or not item 3 holds it too' \
        "invoke the reviewer skill the pipeline's result names (the one after the arrow when the auditor routed; the one item 1 gives when none is named)" \
        'A ticket that finished with status done, for which neither a `review_result` nor the review the swarm ran itself on the best-of-N attempt it chose reached this step, is held as an unfinished review, with the reason `no review result` and the class `review`' \
        '(an advisory ticket has no review and is not held)'; do
        grep -qF -- "$p" <<<"$(_flat "$SWARM_SKILL")" || { echo "missing in swarm skill: $p"; return 1; }
    done
    for p in 'The report lists, for each finished ticket, its `review_result` copied word for word from that ticket'"'"'s entry in `results`' \
        '`results` (one entry per ticket that finished with status done' \
        'for a ticket that a Step 3.5 re-run finished, from that re-run'"'"'s own result'; do
        grep -qF -- "$p" <<<"$(_flat "$TEAM_LEAD_SKILL")" || { echo "missing in team-lead skill: $p"; return 1; }
    done
    grep -qF -- '- Scout reviews: {N} clean, {N} with issues, {N} unfinished' "$RETRO_SKILL" || return 1
    ! grep -qF 'not a count of issues' "$CYRUS_SKILL" || return 1
    for p in 'This item applies first, whenever a blocking issue stands' \
        'the issues are shown and `fix N` is offered' \
        'these options are added to `fix N`, not put in its place, and `accept N` is not offered while a blocking issue stands' \
        '`recheck N` runs the review again in this session, not inside the pipeline: invoke the reviewer skill the pipeline'"'"'s result names' \
        'the new result is classified by items 2 to 4 like the first' \
        'After `fix N` the pipeline'"'"'s reviewer runs again on the fixed branch, and that result is classified by items 2 to 4 in the same way' \
        'approved tickets (item 2: the reviewer passed with no blocking issue and the review is not unfinished)' \
        'For held tickets (item 3, blocking issues; item 4, an unfinished review; or both)' \
        'is logged by its first word, `unfinished`' \
        'An attempt whose review is `INCOMPLETE` or `DELTA ONLY`, or carries'; do
        grep -qF -- "$p" <<<"$(_flat "$SWARM_SKILL")" || { echo "missing in swarm skill: $p"; return 1; }
    done
    grep -qF "with the implementer's review_result value copied word for word" "$WAVES" || return 1
    grep -qF 'with the `review_result` value copied word for word' <<<"$(_flat "$TEAM_LEAD_SKILL")" || return 1
    ! grep -qF 'offer `review N`' "$SWARM_SKILL" || return 1
    grep -qF "the pipeline's \`review_result\` word as reported, unchanged" <<<"$(_flat "$SWARM_SKILL")" || return 1
    grep -qF -- '- Ranger reviews: {N} clean, {N} with issues, {N} unfinished' "$RETRO_SKILL"
}

@test "a review the auditor starts in autonomous mode shows no menu, whichever reviewer runs" {
    local p a b c
    grep -qF 'The mode: say `autonomous` when this audit runs autonomous' <<<"$(_flat "$AUDITOR_SKILL")" || return 1
    p='no step of this skill waits for a user: show no menu, ask for no approval, post nothing, and return the findings to the caller, with a Findings Critique verdict of RETHINK reported as it stands'
    grep -qF -- "$p" <<<"$(_flat "$SCOUT_SKILL")" || return 1
    [ "$(grep -c 'In autonomous mode (the caller passed' "$SCOUT_SKILL")" -eq 1 ] || return 1
    grep -qF 'In autonomous mode (the caller passed `autonomous` or `swarm_mode: true`, or this skill is running inside a sub-agent) no step of this skill waits for a user' <<<"$(_flat "$SCOUT_SKILL")" || return 1
    a="$(_line_of '### Step 1: Identify the PR' "$SCOUT_SKILL")"
    b="$(_line_of 'no step of this skill waits for a user' "$SCOUT_SKILL")"
    c="$(_line_of '### Step 1b: Discover ticket context' "$SCOUT_SKILL")"
    [ -n "$a" ] && [ -n "$b" ] && [ -n "$c" ] || return 1
    [ "$b" -gt "$a" ] && [ "$b" -lt "$c" ] || return 1
    grep -qF '`swarm_mode: true` is set (swarm already tiers Scout vs Ranger by ticket complexity)' <<<"$(_flat "$SCOUT_SKILL")" || return 1
    grep -qF 'When neither is clear, treat the run as autonomous' <<<"$(_flat <(_step1_section))" || return 1
    grep -qF 'above 24 a gated run asks and an autonomous run does not launch' <<<"$(_flat "$TIERS")"
}
