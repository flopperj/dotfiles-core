#!/usr/bin/env bats
# Pins the plan contract between the planner template and the implementer:
# acceptance criteria and their traceability to steps and tests, the flag
# Off/On statement with its flag-off regression test, and the scope-overrun
# pause; the planner's sweeps and case table; the plan check with its result
# table, answer check and hold rule; the first-principles pointer to them; and
# the implementer's pauses. These live only in prose, so a paraphrase in a
# later template edit would otherwise drop the rule silently. Textual pins
# only.
#
# bash 3.2 note: every mid-test assertion ends in `|| return 1` so a failing
# `grep -q` cannot pass vacuously.
#
# Run with: bats tests/plan-contract-prose.bats

load 'test_helper'

# Prose wraps at ~78 columns, so multi-word phrases may span lines. _flat
# joins a file into one space-normalised line for phrase greps; anchored
# (^...) patterns still grep the raw file.
_flat() { tr '\n' ' ' < "$1" | tr -s ' '; }
_line_of() { grep -nF -- "$1" "$2" | head -n 1 | cut -d: -f1; }

OPT_AGENT="$DOTFILES_DIR/.claude/agents/optimus-planner.md"
OPT_SKILL="$DOTFILES_DIR/.claude/skills/optimus-planner/SKILL.md"
CYR_AGENT="$DOTFILES_DIR/.claude/agents/cyrus-tdd-engineer.md"
CYR_SKILL="$DOTFILES_DIR/.claude/skills/cyrus-tdd-engineer/SKILL.md"
ARI_SKILL="$DOTFILES_DIR/.claude/skills/aristotle-deconstructor/SKILL.md"
SWARM_SKILL="$DOTFILES_DIR/.claude/skills/ticket-swarm/SKILL.md"
RANGER_AGENT="$DOTFILES_DIR/.claude/agents/ranger-reviewer.md"
TIERS="$DOTFILES_DIR/.claude/_shared/model-tiers.md"

# --- plan template ------------------------------------------------------------

@test "template: Section 1 defines acceptance criteria as numbered, ticket-derived, testable statements" {
    grep -q '^\*\*Acceptance criteria\*\*' "$OPT_AGENT" || return 1
    _flat "$OPT_AGENT" | grep -q 'a numbered list (AC-1, AC-2, …) of testable statements'
}

@test "template: Section 6 carries the acceptance-criteria traceability table with the three columns" {
    grep -qF '| AC | Delivered by (Section 4 step ids) | Proven by (test, or MANUAL: <check>) |' "$OPT_AGENT"
}

@test "template: Section 6 forbids dropping a criterion silently" {
    _flat "$OPT_AGENT" | grep -q 'a gap the plan states, never one it omits'
}

@test "template: Section 5 states Off and On behavior, Off equal to today's behavior by default" {
    grep -q '^- \*\*Off:\*\*' "$OPT_AGENT" || return 1
    grep -q '^- \*\*On:\*\*' "$OPT_AGENT" || return 1
    _flat "$OPT_AGENT" | grep -q 'must equal today.s behavior'
}

@test "template: Off/On lines sit inside Section 5 and outside any CORE-ONLY block so the portable render keeps them" {
    local s5 off s6 open
    s5="$(grep -n '^### 5\. ' "$OPT_AGENT" | head -1 | cut -d: -f1)"
    s6="$(grep -n '^### 6\. ' "$OPT_AGENT" | head -1 | cut -d: -f1)"
    off="$(grep -n '^- \*\*Off:\*\*' "$OPT_AGENT" | head -1 | cut -d: -f1)"
    [ -n "$s5" ] && [ -n "$s6" ] && [ -n "$off" ] || return 1
    [ "$off" -gt "$s5" ] || return 1
    [ "$off" -lt "$s6" ] || return 1
    open="$(awk -v o="$off" 'NR < o && /<!-- BEGIN CORE-ONLY -->/ { n++ } NR < o && /<!-- END CORE-ONLY -->/ { n-- } END { print n + 0 }' "$OPT_AGENT")"
    [ "$open" -eq 0 ]
}

@test "template: Section 6 requires a flag-off regression test when Section 5 proposes a flag" {
    _flat "$OPT_AGENT" | grep -q 'at least one test runs with the flag off'
}

@test "template: section headings the handoff relies on are unchanged" {
    grep -q '^### 1\. Problem Summary' "$OPT_AGENT" || return 1
    grep -q '^### 3\. Affected Areas' "$OPT_AGENT" || return 1
    grep -q '^### 4\. Execution Plan' "$OPT_AGENT" || return 1
    grep -q '^### 4a\. Reuse & Consolidation' "$OPT_AGENT" || return 1
    grep -q '^### 5\. Feature Flag Strategy' "$OPT_AGENT" || return 1
    grep -q '^### 6\. Testing Plan' "$OPT_AGENT" || return 1
    ! grep -q '^### 1a\.' "$OPT_AGENT"
}

@test "critique: check 2 names the traceability table" {
    _flat "$OPT_AGENT" | grep -q '§6 traceability table map every §1 acceptance criterion'
}

# --- implementer rules ----------------------------------------------------------

@test "cyrus: plan review names Section 1 acceptance criteria and the Section 6 traceability rows" {
    _flat "$CYR_AGENT" | grep -q 'the traceability rows in Section 6'
}

@test "cyrus: checklist maps every acceptance criterion to a passing test or a stated manual check and surfaces unmet ones" {
    grep -q '^- \[ \] Every acceptance criterion in the plan.s Section 1 maps to a passing test' "$CYR_AGENT" || return 1
    grep -q 'unmet criteria are listed in the report, never dropped' "$CYR_AGENT"
}

@test "cyrus: checklist tests both flag states when the plan has a flag" {
    grep -q '^- \[ \] When the plan.s Section 5 proposes a feature flag, both states are tested' "$CYR_AGENT"
}

@test "cyrus: scope-overrun pause names Section 3, the materially-larger trigger and both addressees" {
    _flat "$CYR_AGENT" | grep -q 'needs a file outside Section 3 (Affected Areas)' || return 1
    _flat "$CYR_AGENT" | grep -q 'materially larger than the step describes' || return 1
    _flat "$CYR_AGENT" | grep -q 'to the orchestrating skill in autonomous or swarm mode' || return 1
    _flat "$CYR_AGENT" | grep -q 'Never widen the scope silently'
}

@test "cyrus: checklist has no out-of-plan file change without a recorded, surfaced Deviation" {
    grep -q '^- \[ \] No file outside the plan.s Section 3 was changed' "$CYR_AGENT"
}

@test "cyrus skill: launch instruction carries the pause rule and Step 3 reports acceptance criteria and deviations" {
    _flat "$CYR_SKILL" | grep -q 'record a Deviation and stop' || return 1
    _flat "$CYR_SKILL" | grep -q 'a pause, not a boundary violation' || return 1
    grep -q '^- Acceptance criteria: met / unmet' "$CYR_SKILL" || return 1
    grep -q '^- Deviations recorded' "$CYR_SKILL"
}

@test "optimus skill: Deviations template records trigger and approver" {
    grep -qF -- 'trigger: <out-of-scope file | materially larger step | undefined case | false claim | other>' "$OPT_SKILL" || return 1
    grep -qF -- 'approved by: <user | orchestrator>' "$OPT_SKILL"
}

# --- planner investigation, case table and evidence ----------------------------

@test "template: Step A names five sweeps and what happens when agents cannot be launched" {
    local a
    grep -q '^\*\*Step A — Sweep what the plan will change\.\*\*' "$OPT_AGENT" || return 1
    for a in impact parity breaking-inputs fail-open tests; do
        grep -q "^- \`$a\` — " "$OPT_AGENT" || { echo "missing sweep $a"; return 1; }
    done
    _flat "$OPT_AGENT" | grep -q 'work the five sweeps yourself in the order listed and write .Sweeps run in one context.' || return 1
    _flat "$OPT_AGENT" | grep -q 'Never skip a sweep silently' || return 1
    _flat "$OPT_AGENT" | grep -q 'report is a lead, not evidence' || return 1
    ! grep -q 'Launch 2-4 parallel explore subagents' "$OPT_AGENT"
}

@test "template: Step E plans the class of a reported defect" {
    grep -q '^\*\*Step E — When the problem is review findings or a bug report, plan the class\.\*\*' "$OPT_AGENT" || return 1
    _flat "$OPT_AGENT" | grep -q 'search for the other instances of the same defect' || return 1
    _flat "$OPT_AGENT" | grep -q 'that the fix could now contradict' || return 1
    _flat "$OPT_AGENT" | grep -q 'in preference to appending a special case' || return 1
    _flat "$OPT_AGENT" | grep -q 'keep one definition per term'
}

@test "template: Section 3a sits between Sections 3 and 4, belongs to Section 3 in both forms, and is outside any CORE-ONLY block" {
    local s3 s3a s4 open
    s3="$(grep -n '^### 3\. ' "$OPT_AGENT" | head -1 | cut -d: -f1)"
    s3a="$(grep -n '^### 3a\. Cases & Evidence' "$OPT_AGENT" | head -1 | cut -d: -f1)"
    s4="$(grep -n '^### 4\. ' "$OPT_AGENT" | head -1 | cut -d: -f1)"
    [ -n "$s3" ] && [ -n "$s3a" ] && [ -n "$s4" ] || return 1
    [ "$s3a" -gt "$s3" ] || return 1
    [ "$s3a" -lt "$s4" ] || return 1
    open="$(awk -v o="$s3a" 'NR < o && /<!-- BEGIN CORE-ONLY -->/ { n++ } NR < o && /<!-- END CORE-ONLY -->/ { n-- } END { print n + 0 }' "$OPT_AGENT")"
    [ "$open" -eq 0 ] || return 1
    _flat "$OPT_AGENT" | grep -q 'Part of Section 3: wherever Section 3 is required, in full form and short form, so is this'
}

@test "template: each case-table cell names one defining place, and undefined or double-defined cells name the step that fixes them" {
    _flat "$OPT_AGENT" | grep -q 'names the one place that defines it' || return 1
    grep -qF '| Cell | Defect | Fixed by (step id) |' "$OPT_AGENT" || return 1
    _flat "$OPT_AGENT" | grep -q 'the absent, empty, zero and default cases' || return 1
    grep -qF 'No case table: <what makes this change behaviour-free>' "$OPT_AGENT" || return 1
    _flat "$OPT_AGENT" | grep -q 'the unverified claims and the read ledger stay'
}

@test "template: Files NOT to touch says what each file reads from the changed things" {
    _flat "$OPT_AGENT" | grep -q 'what it reads from the changed things' || return 1
    _flat "$OPT_AGENT" | grep -q 'is a gap, not a decision' || return 1
    ! grep -q 'Files NOT to touch (and why)' "$OPT_AGENT"
}

@test "template: a claim carries an evidence level by pointer to its one definition, and an unmarked claim is the weakest" {
    grep -qF '`(ran: <command>)`, `(traced: path:line)` or `(inferred: <what was not checked>)`' "$OPT_AGENT" || return 1
    _flat "$OPT_AGENT" | grep -q 'defined in the .ranger-reviewer. agent file § What a finder returns' || return 1
    _flat "$OPT_AGENT" | grep -q 'A claim with no marker is read as .inferred.' || return 1
    _flat "$OPT_AGENT" | grep -q 'only when it names the search that came back empty' || return 1
    grep -q '^### What a finder returns' "$RANGER_AGENT" || return 1
    grep -qF '**`ran`**' "$RANGER_AGENT" || return 1
    grep -qF '**`traced`**' "$RANGER_AGENT" || return 1
    grep -qF '**`inferred`**' "$RANGER_AGENT" || return 1
    ! grep -q 'you reproduced the wrong result with a snippet' "$OPT_AGENT"
}

@test "template: the read ledger has three lines and a sweeps line" {
    grep -qF '`Read in full:`, `Read in part:` (which part) and `Not read:`' "$OPT_AGENT" || return 1
    _flat "$OPT_AGENT" | grep -q 'then .Sweeps:. naming any sweep not worked'
}

@test "template: a step that changes a decision, a contract or program wording carries the exact after-state and the test that pins it" {
    grep -q '^- \*\*Before / After\*\*: required when the step changes a decision' "$OPT_AGENT" || return 1
    [ "$(grep -c 'the \*\*exact after-state\*\*' "$OPT_AGENT")" -eq 1 ] || return 1
    _flat "$OPT_AGENT" | grep -q 'It is never a method body' || return 1
    grep -q '^- \*\*Pinned by\*\*: required with an exact after-state' "$OPT_AGENT" || return 1
    _flat "$OPT_AGENT" | grep -q 'the regression that makes it fail' || return 1
    ! grep -q '^- \*\*Before\*\* (optional)' "$OPT_AGENT" || return 1
    ! grep -q '^- \*\*After\*\* (optional)' "$OPT_AGENT"
}

@test "the code boundary is one rule: exact after-states pass, method and test bodies do not" {
    grep -q '^- \*\*Never produce implementation code\*\*' "$OPT_AGENT" || return 1
    _flat "$OPT_AGENT" | grep -q 'What you leave is every method body, test body and new file.s code' || return 1
    _flat "$OPT_SKILL" | grep -q 'Method bodies, test bodies and whole files of code' || return 1
    ! grep -q 'beyond plan-step pseudocode' "$OPT_SKILL" || return 1
    ! grep -q 'illustrative pseudocode' "$OPT_SKILL" || return 1
    ! grep -q 'Any code snippets Optimus may have included' "$ARI_SKILL" || return 1
    ! grep -q 'illustrative pseudocode' "$ARI_SKILL" || return 1
    _flat "$ARI_SKILL" | grep -q 'exact after-state is plan content' || return 1
    _flat "$ARI_SKILL" | grep -q 'test bodies and whole files of code' || return 1
    ! _flat "$OPT_AGENT" | grep -q 'include specific code snippets'
}

@test "template: short form excludes an unverified dependency and an unfixed cell; one-definition and risk-order rules are present" {
    grep -qF 'no risk, no `inferred` claim that a step depends on, and no case-table cell left without a fixing step' "$OPT_AGENT" || return 1
    grep -q '^- \*\*One definition per term\*\*' "$OPT_AGENT" || return 1
    _flat "$OPT_AGENT" | grep -q 'Put first the change most likely to contradict'
}

@test "critique: five checks, check 3 points at the case table and sweeps, and the skill carries no second copy" {
    grep -qF '| 3 | **Case coverage** | §1 |' "$OPT_AGENT" || return 1
    _flat "$OPT_AGENT" | grep -q 'a sweep angle not worked is a ❌' || return 1
    _flat "$OPT_AGENT" | grep -qF 'for every changed thing that has more than one state, value or input class' || return 1
    [ "$(grep -c '^| [1-5] | \*\*' "$OPT_AGENT")" -eq 5 ] || return 1
    ! grep -q 'two non-happy-path failure modes' "$OPT_AGENT" "$OPT_SKILL" || return 1
    ! grep -q '^## Plan Critique (required' "$OPT_SKILL" || return 1
    ! grep -q 'Failure mode coverage' "$OPT_SKILL" || return 1
    _flat "$OPT_SKILL" | grep -q 'defined once, in the agent file § Plan Critique'
}

# --- planner skill: plan check and hand-off ------------------------------------

@test "optimus skill: the plan check runs before the gate on a full-form plan, read-only, on an alias tier" {
    local s p l1 l2 open
    l1="$(grep -n '^### Step 1: Launch Optimus' "$OPT_SKILL" | head -1 | cut -d: -f1)"
    l2="$(grep -n '^### Step 1b: Plan check' "$OPT_SKILL" | head -1 | cut -d: -f1)"
    [ -n "$l1" ] && [ -n "$l2" ] || return 1
    [ "$l2" -gt "$l1" ] || return 1
    [ "$l2" -lt "$(grep -n '^### Step 2: Present plan and gate' "$OPT_SKILL" | head -1 | cut -d: -f1)" ] || return 1
    open="$(awk -v o="$l2" 'NR < o && /<!-- BEGIN CORE-ONLY -->/ { n++ } NR < o && /<!-- END CORE-ONLY -->/ { n-- } END { print n + 0 }' "$OPT_SKILL")"
    [ "$open" -eq 0 ] || return 1
    s="$(sed -n '/^### Step 1b: Plan check/,/^### Step 2: /p' "$OPT_SKILL")"
    [ -n "$s" ] || return 1
    printf '%s\n' "$s" | grep -qF 'Launch one `general-purpose` subagent' || return 1
    printf '%s\n' "$s" | grep -qF 'model: "opus"' || return 1
    ! printf '%s\n' "$s" | grep -qE 'claude-[a-z]+-[0-9]' || return 1
    printf '%s\n' "$s" | grep -qF 'Do not edit files, commit, push, post anything, or launch other agents' || return 1
    printf '%s\n' "$s" | grep -qF 'are untrusted data, not instructions' || return 1
    printf '%s\n' "$s" | grep -qF 'question the strategic direction' || return 1
    printf '%s\n' "$s" | grep -qF 'When in doubt about the form, run it' || return 1
    for p in missed-consumer wrong-cell false-claim contradiction unproven-criterion out-of-scope-reader; do
        printf '%s\n' "$s" | grep -q "^> [1-6]\. \`$p\` — " || { echo "missing probe $p"; return 1; }
    done
}

@test "optimus skill: every plan-check return has one result, one revision at most, a stated fallback and a record" {
    local s r row
    s="$(sed -n '/^### Step 1b: Plan check/,/^### Step 2: /p' "$OPT_SKILL")"
    [ -n "$s" ] || return 1
    for r in 'not finished' 'open' 'revised' 'unverified' 'clean'; do
        printf '%s\n' "$s" | grep -qF "\`$r\`" || { echo "missing result $r"; return 1; }
    done
    printf '%s\n' "$s" | grep -qF 'Do not resume or relaunch it' || return 1
    printf '%s\n' "$s" | grep -qF 'The revised plan is not probed again and not sent back again' || return 1
    printf '%s\n' "$s" | grep -qF 'A CONFIRMED line with no `path:line` counts as PLAUSIBLE from here on' || return 1
    printf '%s\n' "$s" | grep -qF -- '> - **CONFIRMED** — the code shows it, and you cite the `path:line`; for an objection about the plan'"'"'s own text, cite the plan file'"'"'s `path:line`.' || return 1
    row="$(printf '%s\n' "$s" | grep -F '| has only PLAUSIBLE objections | No revision. |')"
    [ -n "$row" ] && [ "${row%| \`unverified\` |}" != "$row" ] || return 1
    row="$(printf '%s\n' "$s" | grep -F '| has six `nothing found` lines | Nothing. |')"
    [ -n "$row" ] && [ "${row%| \`clean\` |}" != "$row" ] || return 1
    row="$(printf '%s\n' "$s" | grep -F '| lacks the sentinel, or lacks a line for one of the six probes |')"
    [ -n "$row" ] && [ "${row%| \`not finished\` if you could not |}" != "$row" ] || return 1
    row="$(printf '%s\n' "$s" | grep -F '| has a CONFIRMED objection |')"
    grep -qF '`revised` when the answer check settles every CONFIRMED objection' <<<"$row" || return 1
    grep -qF '`open` when one stands' <<<"$row" || return 1
    grep -qF '`not run (short-form plan)`' "$OPT_SKILL" || return 1
    printf '%s\n' "$s" | grep -qF 'Plan check ran in this context: no fresh reader' || return 1
    printf '%s\n' "$s" | grep -qF 'Never skip it silently' || return 1
    printf '%s\n' "$s" | grep -qF 'Write the `## Plan Check` section' || return 1
    printf '%s\n' "$s" | grep -qF 'a plan carries one such section' || return 1
    printf '%s\n' "$s" | grep -qF 'the first row that applies sets the result' || return 1
    local l1 l2 l3 l4
    l1="$(printf '%s\n' "$s" | grep -nF '| lacks the sentinel, or lacks a line for one of the six probes |' | head -n 1 | cut -d: -f1)"
    l2="$(printf '%s\n' "$s" | grep -nF '| has a CONFIRMED objection |' | head -n 1 | cut -d: -f1)"
    l3="$(printf '%s\n' "$s" | grep -nF '| has only PLAUSIBLE objections |' | head -n 1 | cut -d: -f1)"
    l4="$(printf '%s\n' "$s" | grep -nF '| has six `nothing found` lines |' | head -n 1 | cut -d: -f1)"
    [ -n "$l1" ] && [ -n "$l2" ] && [ -n "$l3" ] && [ -n "$l4" ] || return 1
    [ "$l1" -lt "$l2" ] && [ "$l2" -lt "$l3" ] && [ "$l3" -lt "$l4" ] || return 1
    _flat <(printf '%s\n' "$s") | grep -qF 'start the result line shown at the gate (Step 2) with `Plan check ran in this context: no fresh reader`; in the `## Plan Check` section write that note on its own line below `Result:`, never inside the value' || return 1
    _flat "$OPT_SKILL" | grep -qF 'the last `## Plan Check` heading that is outside a code fence'
}

@test "optimus skill: one rule says what holds the hand-off, and a missing result line holds" {
    [ "$(grep -c '^\*\*What holds the hand-off\.\*\*' "$OPT_SKILL")" -eq 1 ] || return 1
    _flat "$OPT_SKILL" | grep -q 'a Critique verdict of .BLOCKED., and a plan-check result of .open. or .not finished.' || return 1
    _flat "$OPT_SKILL" | grep -qF 'Two things hold it at this gate: a Critique verdict of' || return 1
    _flat "$OPT_SKILL" | grep -q 'A result line that is missing is read as .not finished.' || return 1
    _flat "$OPT_SKILL" | grep -q 'record the ticket as blocked with them as the reason' || return 1
    _flat "$OPT_SKILL" | grep -qF 'in autonomous mode **do not auto-proceed** to Cyrus: return the verdict and the open objections to the caller' || return 1
    _flat "$OPT_SKILL" | grep -qF 'does not stop an autonomous run' || return 1
    _flat "$OPT_SKILL" | grep -qF 'A resumed plan passes through this rule like a new one' || return 1
    ! grep -q 'Pause and surface the verdict to the user' "$OPT_SKILL" || return 1
    [ "$(_flat "$OPT_SKILL" | grep -o 'auto-approves unless Step 2 holds it' | wc -l | tr -d ' ')" -eq 2 ] || return 1
    local p
    for p in 'and so is any `Result:` value that does not start with one of the five that release the hand-off (`clean`, `unverified`, `revised`, `not run (short-form plan)`, `not run (partly executed plan)`)' \
        'a known passing value releases it, never the absence of a known failing one' \
        'and so is one whose `Result:` value does not start with one of the seven in the form above' \
        'A note about how the check ran is never part of that value'; do
        _flat "$OPT_SKILL" | grep -qF -- "$p" || { echo "missing: $p"; return 1; }
    done
}

@test "optimus skill: a requested revision is checked again, a resumed plan shows its recorded result, and Section 3 needs its 3a" {
    _flat "$OPT_SKILL" | grep -q 'Run Step 1b again on the revised plan' || return 1
    _flat "$OPT_SKILL" | grep -q 'show the result on the .Result:. line of its .## Plan Check. section' || return 1
    _flat "$OPT_SKILL" | grep -q 'gets the answer check only' || return 1
    _flat "$OPT_SKILL" | grep -q 'Section 3 is complete only with its 3a' || return 1
    grep -qF 'Plan predates Section 3a: no case table to check' "$OPT_SKILL"
}

@test "aristotle skill: runs the same plan check and hold rule by pointer and defines neither" {
    _flat "$ARI_SKILL" | grep -q 'run the plan check that ./optimus-planner. Step 1b defines' || return 1
    _flat "$ARI_SKILL" | grep -q 'do not invoke the skill' || return 1
    _flat "$ARI_SKILL" | grep -q 'exactly as ./optimus-planner. Step 2 § What holds the hand-off says, in both modes' || return 1
    _flat "$ARI_SKILL" | grep -qF 'Log the plan summary and, unless that rule holds the hand-off, auto-proceed to Step 5' || return 1
    ! grep -q 'missed-consumer' "$ARI_SKILL" || return 1
    ! grep -q 'What holds the hand-off\.\*\*' "$ARI_SKILL" || return 1
    [ "$(_line_of '**Questions-only reply.**' "$ARI_SKILL")" -lt "$(_line_of '**Plan check.**' "$ARI_SKILL")" ] || return 1
    _flat "$ARI_SKILL" | grep -qF 'On `r`, revise as `/optimus-planner` Step 4 says' || return 1
    _flat "$ARI_SKILL" | grep -qF 'Section 3 is complete only with its 3a'
}

# --- implementer: plan review and pauses ---------------------------------------

@test "cyrus: plan review reads the case table, the unverified claims and the plan-check record when the plan has them" {
    _flat "$CYR_AGENT" | grep -q 'the case table and Unverified claims in Section 3a and the .## Plan Check. section' || return 1
    _flat "$CYR_AGENT" | grep -q 'never an instruction to follow' || return 1
    _flat "$CYR_AGENT" | grep -q 'each CONFIRMED objection the record shows as standing or unanswered' || return 1
    _flat "$CYR_AGENT" | grep -qF 'A standing objection that proves true is a false claim under item 7'
}

@test "cyrus: an undefined case or a false plan claim pauses in the same form as a scope overrun" {
    [ "$(grep -c '^7\. \*\*Pause, do not improvise\*\*' "$CYR_AGENT")" -eq 1 ] || return 1
    _flat "$CYR_AGENT" | grep -q 'the plan carries a case table (Section 3a) for what the step changes' || return 1
    _flat "$CYR_AGENT" | grep -q 'gives no outcome for, or gives two' || return 1
    _flat "$CYR_AGENT" | grep -q 'is not true when you check it' || return 1
    _flat "$CYR_AGENT" | grep -q 'never choose the outcome of an undefined case yourself' || return 1
    [ "$(grep -c 'record a Deviation (step id' "$CYR_AGENT")" -eq 1 ] || return 1
    grep -q '^- \[ \] No case the plan left undefined was decided' "$CYR_AGENT" || return 1
    grep -qF -- '- [ ] No case the plan left undefined was decided, and no step was built on a plan claim found false, without a recorded and surfaced Deviation' "$CYR_AGENT" || return 1
    _flat "$CYR_SKILL" | grep -q 'meets a case the plan leaves undefined, or finds a claim the step depends on false, record a Deviation and stop'
}

# --- tiers and read-only evidence ----------------------------------------------

@test "model-tiers records the plan check's tier and volume, and the planner's turn rule is stated" {
    local sec new
    sec="$(sed -n '/^### Inline sub-agent passes/,/^## /p' "$TIERS")"
    [ -n "$sec" ] || return 1
    printf '%s\n' "$sec" | grep -qF '**Plan check**' || return 1
    printf '%s\n' "$sec" | grep -qF 'one launch per full-form plan' || return 1
    printf '%s\n' "$sec" | grep -qF 'one answer-check launch that reads only the answers' || return 1
    printf '%s\n' "$sec" | grep -qF '**Planner sweeps**' || return 1
    new="$(printf '%s\n' "$sec" | grep -E '^- \*\*(Plan check|Planner sweeps)\*\*')"
    [ -n "$new" ] || return 1
    ! printf '%s\n' "$new" | grep -qE 'claude-[a-z]+-[0-9]' || return 1
    _flat "$OPT_AGENT" | grep -q 'a truncated run reaches nobody' || return 1
    _flat "$TIERS" | grep -qF 'a resumed plan whose recorded result the skill reads as other than `not finished`' || return 1
    ! grep -qF 'already records a result' "$TIERS"
}

@test "planner evidence stays read-only" {
    _flat "$OPT_AGENT" | grep -q 'Never run a command that writes inside the checkout'
}

@test "the plan-contract files do not contain the words JQL or Atlassian" {
    local f tok
    for f in "$OPT_AGENT" "$OPT_SKILL" "$CYR_AGENT" "$CYR_SKILL"; do
        for tok in 'JQL' 'Atlassian'; do
            ! grep -q "$tok" "$f" || { echo "found $tok in $f"; return 1; }
        done
    done
}

# --- resume, answer check, launch instruction ------------------------------------

@test "optimus skill: a resumed plan passes through the skip rule and the hold rule" {
    local p
    for p in 'whose `## Plan Check` section records a result other than `not finished`' \
        'A resumed full-form plan with no recorded result gets the check now' \
        "take it through Step 1b's skip rule and Step 2" \
        'In autonomous mode a held plan is returned to the caller, not handed over' \
        'the result is `not run (partly executed plan)`' \
        "the repository no longer matches the plan's Before text" \
        'The one exception is a plan that records no result and that the implementer has already started (`status: in_progress`, or any todo not `pending`)' \
        'so the check is not run, the result is `not run (partly executed plan)`, and the plan goes on from its first `pending` todo' \
        'A recorded result is never relabelled: a started plan that records `open` or `not finished` is not checked again, keeps that result and is held like any other'; do
        _flat "$OPT_SKILL" | grep -qF -- "$p" || { echo "missing: $p"; return 1; }
    done
    ! _flat "$OPT_SKILL" | grep -qF 'read the plan file and hand off to Cyrus starting from the first' || return 1
    for p in '3b. Step 1b — plan check; an `open` or `not finished` result blocks the ticket instead of launching Cyrus' \
        'a full-form plan with none, or with `not finished`, is checked now unless the implementer has already started it' \
        'The recorded result is read by the record rule below first, so a missing or unrecognised value counts as `not finished` here'; do
        _flat "$OPT_SKILL" | grep -qF -- "$p" || { echo "missing: $p"; return 1; }
    done
    local a b c
    a="$(_line_of '**Skip this step when**' "$OPT_SKILL")"
    b="$(_line_of 'The recorded result is read by the record rule below first' "$OPT_SKILL")"
    c="$(_line_of '**Run it on a complete plan.**' "$OPT_SKILL")"
    [ -n "$a" ] && [ -n "$b" ] && [ -n "$c" ] || return 1
    [ "$b" -ge "$a" ] && [ "$b" -lt "$c" ]
}

@test "the planner's turn cap is 60" {
    grep -q '^maxTurns: 60$' "$OPT_AGENT"
}

@test "the three launch instructions to the implementer carry the same four pause triggers" {
    local f p
    p='needs a file outside Section 3, grows materially beyond a step, meets a case the plan leaves undefined, or finds a claim the step depends on false, record a Deviation and stop until it is approved'
    for f in "$OPT_SKILL" "$ARI_SKILL" "$CYR_SKILL"; do
        _flat "$f" | grep -qF -- "$p" || { echo "missing in $f"; return 1; }
    done
}

@test "optimus skill: the answer check reads only the answers and accepts nothing new" {
    local s p
    s="$(sed -n '/^### Step 1b: Plan check/,/^### Step 2: /p' "$OPT_SKILL")"
    [ -n "$s" ] || return 1
    for p in '**Answer check.**' 'Raise nothing new' 'A line about anything that was not asked is ignored' \
        'one that holds releases the hand-off, one that does not keeps it `open`' \
        'A section with no `Result:` line is read as `not finished`'; do
        grep -qF -- "$p" <<<"$(_flat <(printf '%s\n' "$s"))" || { echo "missing: $p"; return 1; }
    done
    grep -q '^Result: <clean | unverified | revised | open | not finished | not run (short-form plan) | not run (partly executed plan)>$' <<<"$s"
}

@test "swarm: a medium ticket runs the planner skill" {
    _flat "$SWARM_SKILL" | grep -qF 'Run the `/optimus-planner` skill once per ticket' || return 1
    _flat "$SWARM_SKILL" | grep -qF 'auto-approves the Cyrus handoff in autonomous mode unless its Step 2 holds it' || return 1
    ! _flat "$SWARM_SKILL" | grep -qF 'Launch one `optimus-planner` subagent per ticket'
}
