#!/usr/bin/env bats
# Contract tests for the workflow meta-block checks in scripts/lint-agents.sh
#
# Workflow scripts (.claude/workflows/*.js) are discovered by slash-command
# name, so every file must carry an `export const meta` block with `name`
# and `description` fields, and the name must match the filename stem —
# otherwise the workflow resolves under an unexpected command or not at all.
#
# CI has no model access and cannot execute workflows, so these checks are
# static text analysis plus one node-gated case that runs an extracted
# helper. `node --check` and that case run only when node is installed
# (node is NOT a core dependency); its absence emits a WARN or a skip,
# never a FAIL.
#
# Run with: bats tests/workflows-meta.bats

setup() {
    CORE_DIR="$(realpath "$BATS_TEST_DIRNAME/..")"
    export CORE_DIR
    LINT="$CORE_DIR/scripts/lint-agents.sh"
    export LINT

    SCRATCH="$(mktemp -d)"
    export SCRATCH

    # Empty agents/skills dirs isolate the workflow checks from the real
    # repo's agent and skill files.
    mkdir -p "$SCRATCH/agents" "$SCRATCH/skills" "$SCRATCH/workflows"
    WF_DIR="$SCRATCH/workflows"
    export WF_DIR
}

teardown() {
    rm -rf "$SCRATCH"
}

_run_lint() {
    run bash "$LINT" --agents-dir "$SCRATCH/agents" --skills-dir "$SCRATCH/skills" --workflows-dir "$WF_DIR"
}

_write_valid_workflow() {
    # $1 = filename stem
    cat > "$WF_DIR/$1.js" <<EOF
export const meta = {
  name: '$1',
  description: 'Fixture workflow for lint contract tests.',
}

log('fixture body')
EOF
}

# ---------------------------------------------------------------------------
# Flag plumbing
# ---------------------------------------------------------------------------

@test "lint-agents.sh accepts --workflows-dir and exits 0 on an empty dir" {
    _run_lint
    [ "$status" -eq 0 ]
}

@test "lint-agents.sh still rejects unknown flags" {
    run bash "$LINT" --bogus-flag x
    [ "$status" -eq 1 ]
}

# ---------------------------------------------------------------------------
# Meta-block contract
# ---------------------------------------------------------------------------

@test "valid workflow passes all meta checks" {
    _write_valid_workflow "sample-flow"
    _run_lint
    [ "$status" -eq 0 ]
    [[ "$output" == *"PASS"* ]]
    [[ "$output" != *"FAIL"* ]]
}

@test "workflow without export const meta fails" {
    echo "log('no meta here')" > "$WF_DIR/bare.js"
    _run_lint
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL"* ]]
}

@test "workflow meta without name field fails" {
    cat > "$WF_DIR/anon.js" <<'EOF'
export const meta = {
  description: 'Has no name field.',
}
EOF
    _run_lint
    [ "$status" -eq 1 ]
}

@test "workflow meta without description field fails" {
    cat > "$WF_DIR/undescribed.js" <<'EOF'
export const meta = {
  name: 'undescribed',
}
EOF
    _run_lint
    [ "$status" -eq 1 ]
}

@test "workflow whose meta name mismatches the filename stem fails" {
    cat > "$WF_DIR/actual-name.js" <<'EOF'
export const meta = {
  name: 'different-name',
  description: 'Name does not match filename stem.',
}
EOF
    _run_lint
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL"* ]]
}

# ---------------------------------------------------------------------------
# node --check: conditional, never a hard requirement
# ---------------------------------------------------------------------------

@test "syntax error fails when node is available" {
    if ! command -v node > /dev/null 2>&1; then
        skip "node not installed"
    fi
    cat > "$WF_DIR/broken.js" <<'EOF'
export const meta = {
  name: 'broken',
  description: 'Syntactically broken body.',
}
this is not javascript at all (((
EOF
    _run_lint
    [ "$status" -eq 1 ]
}

@test "node absent: syntax check is skipped with WARN, not FAIL" {
    # Build a PATH containing every tool lint-agents.sh needs except node.
    local stub="$SCRATCH/nonode-bin"
    mkdir -p "$stub"
    local tool
    for tool in bash grep sed head basename dirname cat realpath; do
        ln -sf "$(command -v "$tool")" "$stub/$tool"
    done
    if PATH="$stub" command -v node > /dev/null 2>&1; then
        skip "node still resolvable under restricted PATH"
    fi

    _write_valid_workflow "sample-flow"
    run bash -c 'PATH="$1" bash "$LINT" --agents-dir "$SCRATCH/agents" --skills-dir "$SCRATCH/skills" --workflows-dir "$WF_DIR"' _ "$stub"
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN"* ]]
    [[ "$output" != *"FAIL"* ]]
}

# ---------------------------------------------------------------------------
# Deterministic-arithmetic pin: code-auditor-score weights and bands
# ---------------------------------------------------------------------------
# CI cannot execute workflows (no model access; node is not a core
# dependency), so the determinism claim is enforced by static text
# analysis: grep the constants out of the .js and compare numerically.
# Fail-closed: if the grep finds no WEIGHTS line (e.g. the constant was
# renamed), the test FAILS rather than silently pinning nothing.

@test "code-auditor-score weights are pinned at 40/35/25 and sum to 1.0" {
    local wf="$CORE_DIR/.claude/workflows/code-auditor-score.js"
    [ -f "$wf" ]

    local line
    line="$(grep -E '^const WEIGHTS' "$wf" || true)"
    # Fail-closed on extraction: a renamed/missing constant must FAIL, not skip.
    [ -n "$line" ]

    [[ "$line" == *"structural: 0.40"* ]]
    [[ "$line" == *"impact: 0.35"* ]]
    [[ "$line" == *"scope: 0.25"* ]]

    # Scaled-integer sum: float equality on 0.40+0.35+0.25 is not reliable.
    local sum
    sum="$(printf '%s\n' "$line" | grep -oE '0\.[0-9]+' | awk '{ s += $1 * 100 } END { printf "%d", s + 0.5 }')"
    [ -n "$sum" ]
    [ "$sum" -eq 100 ]

    # Band cut-points are the other half of the routing contract
    # (Low 0-39, Medium 40-69, High 70-100); they are hoisted constants,
    # so pin them here too — same fail-closed extraction.
    local low_line medium_line
    low_line="$(grep -E '^const LOW_MAX' "$wf" || true)"
    medium_line="$(grep -E '^const MEDIUM_MAX' "$wf" || true)"
    [ -n "$low_line" ]
    [ -n "$medium_line" ]
    [[ "$low_line" == *"= 39"* ]]
    [[ "$medium_line" == *"= 69"* ]]
}

# ---------------------------------------------------------------------------
# args descriptor shape
# ---------------------------------------------------------------------------
# `args` may arrive as a JSON object; a raw String() coercion hands the
# scorers "[object Object]". The behavioral half needs node (optional
# dependency) and skips without it.

@test "code-auditor-score renders object and array args as text, never [object Object]" {
    local wf="$CORE_DIR/.claude/workflows/code-auditor-score.js"
    [ -f "$wf" ]

    [ -z "$(grep -E 'String\(args' "$wf" || true)" ]
    grep -qE '^const TARGET = describeTarget\(withoutAutonomousFlag\(args\)\)' "$wf"

    command -v node >/dev/null 2>&1 || skip "node not installed (not a core dependency)"

    local fn
    fn="$(sed -n '/^function describeTarget/,/^}/p' "$wf")"
    [ -n "$fn" ]

    run node -e "$fn
const cases = [
  [{ pr: 482, autonomous: true }, 'pr: 482; autonomous: true'],
  [{ pr: 482, autonomous: false }, 'pr: 482'],
  [['src/a.ts', 'src/b.ts'], 'src/a.ts src/b.ts'],
  ['  PR #482 autonomous ', 'PR #482 autonomous'],
  [482, '482'],
  [null, ''],
  [undefined, '']
]
for (const [input, want] of cases) {
  const got = describeTarget(input)
  if (got !== want) {
    console.error('describeTarget(' + JSON.stringify(input) + ') = ' + JSON.stringify(got) + ', want ' + JSON.stringify(want))
    process.exit(1)
  }
  if (got.includes('[object Object]')) { console.error('leaked [object Object]'); process.exit(1) }
}
console.log('ok')"
    [ "$status" -eq 0 ]
    [[ "$output" == *"ok"* ]]
}

# ---------------------------------------------------------------------------
# autonomous flag detection
# ---------------------------------------------------------------------------
# The autonomous flag is derived from the raw args, not from the rendered
# descriptor text: a branch such as feature/autonomous-login must not flip
# swarm-mode escalation, and {autonomous: 'false'} must not read as true.

@test "code-auditor-score derives the autonomous flag from raw args, not rendered text" {
    local wf="$CORE_DIR/.claude/workflows/code-auditor-score.js"
    [ -f "$wf" ]

    grep -qE '^const AUTONOMOUS = isAutonomous\(args\)' "$wf"
    [ -z "$(grep -F '\bautonomous\b' "$wf" || true)" ]

    command -v node >/dev/null 2>&1 || skip "node not installed (not a core dependency)"

    local fns
    fns="$(sed -n '/^function describeTarget/,/^}/p;/^function isAutonomous/,/^}/p;/^function assertTarget/,/^}/p' "$wf")"
    [ -n "$fns" ]

    run node -e "$fns
const flagCases = [
  [{ autonomous: true }, true],
  [{ pr: 482, autonomous: true }, true],
  [{ autonomous: 'false' }, false],
  [{ autonomous: 'true' }, false],
  [{ autonomous: 0 }, false],
  [{ autonomous: false }, false],
  [{ enabled: false }, false],
  [{ branch: 'feature/autonomous-login' }, false],
  ['feature/autonomous-login', false],
  ['branch feature/autonomous-login', false],
  ['branch feature/autonomous', false],
  ['PR #482 autonomous', true],
  ['branch feature/x AUTONOMOUS  ', true],
  ['src/a.ts src/b.ts autonomous', true],
  ['autonomous PR #482', false],
  ['PR #482', false],
  [0, false],
  ['', false],
  [[], false],
  [{}, false],
  [null, false],
  [undefined, false]
]
for (const [input, want] of flagCases) {
  const got = isAutonomous(input)
  if (got !== want) {
    console.error('isAutonomous(' + JSON.stringify(input) + ') = ' + got + ', want ' + want)
    process.exit(1)
  }
}
console.log('ok')"
    [ "$status" -eq 0 ]
    [[ "$output" == *"ok"* ]]
}

@test "code-auditor-score fails fast on an empty or flag-only target and accepts a populated one" {
    local wf="$CORE_DIR/.claude/workflows/code-auditor-score.js"
    [ -f "$wf" ]

    grep -qE '^assertTarget\(TARGET\)' "$wf"
    grep -qE '^const TARGET = describeTarget\(withoutAutonomousFlag\(args\)\)' "$wf"

    command -v node >/dev/null 2>&1 || skip "node not installed (not a core dependency)"

    local fns
    fns="$(sed -n '/^function describeTarget/,/^}/p;/^function isAutonomous/,/^}/p;/^function withoutAutonomousFlag/,/^}/p;/^function assertTarget/,/^}/p' "$wf")"
    [ -n "$fns" ]

    run node -e "$fns
const render = (v) => describeTarget(withoutAutonomousFlag(v))
const empties = [{}, '', [], null, undefined, {enabled: false}, '   ',
  'autonomous', '  Autonomous  ', {autonomous: true}, {autonomous: true, other: null}]
for (const empty of empties) {
  let threw = false
  try { assertTarget(render(empty)) } catch (e) { threw = /no review target/i.test(e.message) }
  if (!threw) { console.error('empty target not rejected: ' + JSON.stringify(empty)); process.exit(1) }
}
for (const ok of ['PR #482', { pr: 482 }, ['src/a.ts'], 'PR #482 autonomous', { pr: 482, autonomous: true }]) {
  assertTarget(render(ok))
}
if (render('PR #482 autonomous') !== 'PR #482') { console.error('flag not stripped from string: ' + render('PR #482 autonomous')); process.exit(1) }
if (render({ pr: 482, autonomous: true }) !== 'pr: 482') { console.error('flag not dropped from object'); process.exit(1) }
if (render('feature/autonomous-login') !== 'feature/autonomous-login') { console.error('branch name mangled'); process.exit(1) }
if (render(['PR #482', 'autonomous']) !== 'PR #482') { console.error('array flag not stripped'); process.exit(1) }
console.log('ok')"
    [ "$status" -eq 0 ]
    [[ "$output" == *"ok"* ]]
}

# ---------------------------------------------------------------------------
# Real repo state
# ---------------------------------------------------------------------------

@test "repo .claude/workflows directory exists" {
    [ -d "$CORE_DIR/.claude/workflows" ]
}

@test "lint-agents.sh passes against the real repo" {
    run bash "$LINT"
    [ "$status" -eq 0 ]
}

# ---------------------------------------------------------------------------
# team-lead-waves args shape
# ---------------------------------------------------------------------------
# team-lead/SKILL.md tells callers to pass the wave plan as a JSON object;
# JSON.parse(String(object)) is "[object Object]" and yields a null plan.
# The behavioral half needs node (optional dependency) and skips without it.

@test "team-lead-waves accepts the wave plan as an object or a JSON string" {
    local wf="$CORE_DIR/.claude/workflows/team-lead-waves.js"
    [ -f "$wf" ]

    [ -z "$(grep -E 'JSON\.parse\(String\(args' "$wf" || true)" ]
    grep -qE '^const plan = planFromArgs\(args\)' "$wf"

    command -v node >/dev/null 2>&1 || skip "node not installed (not a core dependency)"

    local fn
    fn="$(sed -n '/^function planFromArgs/,/^}/p' "$wf")"
    [ -n "$fn" ]

    run node -e "$fn
const plan = { waves: [{ index: 1, tickets: ['PROJ-1'], parallel: false }], domain: 'backend' }
const cases = [
  [plan, plan],
  [JSON.stringify(plan), plan],
  ['not json', null],
  ['', null],
  [undefined, null],
  [null, null]
]
for (const [input, want] of cases) {
  const got = planFromArgs(input)
  if (JSON.stringify(got) !== JSON.stringify(want)) {
    console.error('planFromArgs(' + JSON.stringify(input) + ') = ' + JSON.stringify(got) + ', want ' + JSON.stringify(want))
    process.exit(1)
  }
}
console.log('ok')"
    [ "$status" -eq 0 ]
    [[ "$output" == *"ok"* ]]
}

@test "team-lead-waves prompt carries unbounded only when plan.unbounded is boolean true" {
    local wf="$CORE_DIR/.claude/workflows/team-lead-waves.js"
    [ -f "$wf" ]

    command -v node >/dev/null 2>&1 || skip "node not installed (not a core dependency)"

    local code
    code="$(awk '/^function planFromArgs/ {on=1} on {print} on && /^const pipelinePromptFor/ {seen=1} seen && /^}/ {exit}' "$wf")"
    [ -n "$code" ]
    printf '%s\n' "$code" | grep -q 'pipelinePromptFor' || return 1

    printf '%s\n' "$code" > "$SCRATCH/prompt-logic.js"
    run node -e "
const fs = require('fs')
const code = fs.readFileSync(process.argv[1], 'utf8')
const promptFor = (args) => new Function('args', code + '; return pipelinePromptFor(\"PROJ-1\", 1, \"\")')(args)
const base = { waves: [{ index: 1, tickets: ['PROJ-1'], parallel: false }] }
const cases = [
  [{ ...base, unbounded: true }, true],
  [{ ...base, unbounded: false }, false],
  [{ ...base, unbounded: 'true' }, false],
  [base, false],
  [JSON.stringify({ ...base, unbounded: true }), true]
]
for (const [input, want] of cases) {
  const got = promptFor(input).includes('unbounded: true')
  if (got !== want) {
    console.error('unbounded in prompt for ' + JSON.stringify(input) + ' = ' + got + ', want ' + want)
    process.exit(1)
  }
}
console.log('ok')" "$SCRATCH/prompt-logic.js"
    [ "$status" -eq 0 ]
    [[ "$output" == *"ok"* ]]
}

@test "team-lead-waves returns each done ticket's summary under results, word for word" {
    local wf="$CORE_DIR/.claude/workflows/team-lead-waves.js"
    [ -f "$wf" ]
    grep -qF 'result = { waves, sequencing_reasons: sequencingReasons, domain, blocked, advisory, results: ticketResults }' "$wf" || return 1
    jq -e '(.required | index("results")) and (.properties.results.items.required == ["ticket", "status", "summary"])' \
        "$CORE_DIR/.claude/workflows/schemas/swarm-context.json" >/dev/null || return 1

    command -v node >/dev/null 2>&1 || skip "node not installed (not a core dependency)"

    sed 's/^export const meta/const meta/' "$wf" > "$SCRATCH/waves-body.js"
    run node -e "
const fs = require('fs')
const body = fs.readFileSync(process.argv[1], 'utf8') + '\nreturn result'
const AsyncFunction = Object.getPrototypeOf(async function () {}).constructor
const run = new AsyncFunction('args', 'agent', 'parallel', 'phase', 'log', body)
const replies = {
  'PROJ-1': { ticket: 'PROJ-1', status: 'done', summary: 'built x; review_result: unfinished — no review result', files_touched: ['a.js'] },
  'PROJ-2': { ticket: 'PROJ-2', status: 'blocked', summary: 'tests failed', files_touched: [] },
  'PROJ-3': { ticket: 'PROJ-3', status: 'advisory', summary: 'config change', verdict: 'not code', files_touched: [] },
  'PROJ-4': { ticket: 'PROJ-4', status: 'done', summary: 'built y; review_result: passed', files_touched: ['b.js', 'c.js'] }
}
const agent = async (prompt) => replies[/Ticket: (\S+)/.exec(prompt)[1]]
const parallel = async (thunks) => Promise.all(thunks.map((t) => t()))
const args = { waves: [{ index: 1, tickets: ['PROJ-1', 'PROJ-2', 'PROJ-3'], parallel: true }, { index: 2, tickets: ['PROJ-4'], parallel: false }], domain: 'backend' }
run(args, agent, parallel, () => {}, () => {}).then((r) => {
  const want = [
    { ticket: 'PROJ-1', status: 'done', summary: replies['PROJ-1'].summary, files: ['a.js'] },
    { ticket: 'PROJ-4', status: 'done', summary: replies['PROJ-4'].summary, files: ['b.js', 'c.js'] }
  ]
  if (JSON.stringify(r.results) !== JSON.stringify(want)) {
    console.error('results = ' + JSON.stringify(r.results))
    process.exit(1)
  }
  return run('not json', agent, parallel, () => {}, () => {})
}).then((r) => {
  if (r.results !== null) { console.error('invalid plan results = ' + JSON.stringify(r.results)); process.exit(1) }
  console.log('ok')
}).catch((e) => { console.error(e); process.exit(1) })" "$SCRATCH/waves-body.js"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"ok"* ]]
}
