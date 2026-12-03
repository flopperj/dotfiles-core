# Changelog

> **How to update:** The pre-commit hook (`scripts/pre-commit.sh`) is auto-installed by `install.sh`. It runs a fast leakage check (`scripts/check-no-leakage.sh`) and re-renders the generated `CLAUDE.md.generated` and `AGENTS.md.generated` files on every commit. A pre-push gate (`scripts/pre-push.sh`, also auto-installed) scans every outgoing commit's tree and metadata before it leaves the machine. CI runs lint, consult-grammar, and the test suite (including synthetic-token leakage mechanism tests) on every PR; the company-token scan is a separate step that runs only when guard data is present on the runner. If you bypass the hooks or work in a context where hooks cannot run, keep this file current manually. Each release heading links to the diff on the public mirror.

## v1.29.0 — 2026-12-02 (Ranger finders by angle, coverage check, no confidence cut; planner sweeps, case table, plan check)

Ranger was written to fan out six sub-agents from inside the agent, but a Ranger launched as a sub-agent usually reviewed the whole diff in one context, so a large PR was skimmed. Its one bug-finding step was a shallow scan of changed lines, real findings rated under 80 were discarded before anyone checked them, every later pass could only remove findings, and a series of re-reviews of fix commits could stand in for a review of the whole PR. The `/ranger-reviewer` skill now launches the finders itself, one per angle, and checks that every changed file was read. Optimus plans now state what consumes each thing they change and what every case does, and a fresh reader checks a plan against the code before it is implemented.

### Added

- Ranger SKILL.md `### Step 2: Launch the finders`: the orchestrator sizes the diff (documentation-only, trivial, standard, large), states the launch count, and launches one `ranger-reviewer` finder per angle in a single message. A large diff is split into file groups, with `correctness` and `breaking-inputs` launched once per group. Waves are capped at 16 launches, and a gated run asks above 24. A PR with no changed source file has its own shape: one `conventions` finder with `Files: none` runs the hand-edit check as the whole review, and none launches when every set-aside file is binary or image. When a gated user declines the launch above 24, no review runs and nothing is posted. Posting is offered only in a single-pass review. When the context cannot launch agents the angles run in one context and the summary says so.
- Seven finder angles in `agents/ranger-reviewer.md` (§ Finder angles): `correctness` (hunk by hunk, including behaviour a deleted line used to provide), `breaking-inputs` (realistic inputs at the edge of every pattern, parser, cast and default, above all an ordinary value that looks like the special case), `parity` (sibling paths that must carry the same change, and the same thing delivered twice), `fail-open` (error paths, skipped checks, call volume against time limits, security), `impact`, `tests` and `conventions`.
- A finder may run a throwaway snippet on stdin to check a pattern or conversion against concrete inputs. It never writes to the checkout, installs anything or calls a network service.
- Coverage ledger and gap pass: every finder ends with `Read in full`, `Read in part` and `Not read`. A changed source file counts as covered only when a `correctness` finder's sentinel-terminated ledger lists it under `Read in full`; uncovered files get one more wave; what is still unread is listed under `Not reviewed:`. A deleted file is covered when its base version is read and the behaviour it provided is accounted for. Generated, vendored, lock, snapshot, binary and image files are set aside: they are not source files and are reported on their own `Set aside:` line, never under `Not reviewed:`. The `File groups:` and `Set aside:` launch lines are explained to the finders. A file that looks irrelevant to an angle is read and listed as read; `Not read` means a file that could not be read or was not reached.
- Angle tracking: an angle counts as run only over the files its finder read. Gaps are listed under `Angles not run:` with the reason, and a failed finder is not relaunched automatically. In gated mode the gate's `r` option relaunches finders for what is still open and sends the new candidates through merge, skeptic, trace and critique before the verdict is rebuilt; an autonomous caller reports the lists instead. The coverage line shows `angles 7/7`.
- Sentinel and turn-cap handling: a finder's return ends with the coverage ledger and then `<<task-complete>>` on its own last line. The skill classifies each return in four rows: a `Cannot proceed:` line is recorded and not continued; a harness turn-limit note is continued within the shared document's budget; a sentinel makes the ledger count; anything else is suspected truncation, recorded and not resumed. These rules replace the shared document's halt for finders, and candidates from an unfinished finder are kept and marked. The core build emits `agent_truncated` only for the turn-limit note and for suspected truncation, never for a `Cannot proceed:` return, an error, a timeout or an empty return. The review stops when more than half of the first-pass finders returned so far read nothing, counted across waves: nothing more launches, every changed source file is listed under `Not reviewed:`, and the review reports `INCOMPLETE` with no relaunch offered.
- Hand-edit check for set-aside files: the launch carries a `Set aside:` line with each path's kind, and the `conventions` finder answers from the diff alone, one answer per generated, vendored, lock or snapshot file under `### Hand-edit check`. **Accounted for** means a source, manifest or version file in the PR explains the change. **Hand edit** means the diff itself shows it, and is reported under the Escalation rule. **Not settled** means nothing accounts for the change and nothing shows a hand edit: it is neither a finding nor a candidate, changes no verdict, and is named on the `Set aside:` line. Binary and image files get no question and are counted as not asked. The summary line counts the answers and never says the check was clean.
- Coverage on the paths with no fan-out: the orchestrator's own ledger (fallback) or the single Ranger's ledger is the one ledger and is read the same way, with no gap pass. Requirements Coverage is done by the orchestrator when its analyst cannot run, and its findings go through the same merge and skeptic steps.
- Scope rule (Ranger SKILL.md Step 1) and verdict table (Step 3): a review is full by default. A delta review runs only when asked and never clears a PR: with blocking or important findings it reports BLOCKED or NEEDS CHANGES like any review, and `DELTA ONLY` is what it reports where a full review would say READY, never posted. One table orders the verdicts (BLOCKED, NEEDS CHANGES, `INCOMPLETE` when coverage is open, `DELTA ONLY`, READY). `INCOMPLETE` and `DELTA ONLY` are reported in chat, and their Suggestions can be posted as a pending review with no body. A READY verdict, an approval, or a ready-promotion gate needs a full pass at the current head sha. When a review did not finish (open coverage, a stopped first pass, or a delta), the report's Blockers section starts with a `[review-incomplete]` hold line that is not a finding, so a caller that reads only the blockers holds instead of taking the review for a clean one. A run is gated when the user started it in the conversation and autonomous when the caller says so, when it runs inside a sub-agent, or when that is unclear.
- `tests/reviewer-finders.bats` (45) pins the launch step and its exact launch phrase, the angles, the ledger, the coverage and angle-tracking rules, the sentinel classification, the verdict table, the gate relaunch, set-aside handling, the hand-edit check, the hold line, the set-aside-only shape, the mode rule, the scope rule and the absence of a confidence cut, with a sentence-level detector for confidence cuts that is tested against sample sentences it must and must not catch.
- Planner Step A (`agents/optimus-planner.md`): the planner lists what the plan changes (behaviours, contracts, defaults, and wording that is itself the program) and works five sweeps over each, named after the reviewer's angles: `impact`, `parity`, `breaking-inputs`, `fail-open` and `tests`. It launches one read-only explore sub-agent per sweep when it can launch agents; otherwise it works the sweeps itself and writes `Sweeps run in one context`, and a sweep it does not work is named with the reason. A sub-agent's report is a lead until the cited line is opened, because a summary is the reporter's own assessment. A consumer nobody listed or a state with no outcome is cheapest to find before any code exists.
- `### 3a. Cases & Evidence`, part of Section 3 in full and short form: a case table whose cells each name the one place that defines them, a list of undefined or double-defined cells with the step that fixes each, the unverified claims, and a read ledger. A behaviour-free plan carries one `No case table:` line instead of the first two. Files left out of scope now say what they read from the changed things, so leaving a file alone is a checked decision.
- Evidence levels on claims: a claim a step rests on carries `ran`, `traced` or `inferred`, defined once in the Ranger agent file and pointed at. A claim that something does not exist counts as `traced` only with the empty search named, and an unmarked claim is read as `inferred`. Every `inferred` claim a step depends on is listed, shown at the gate and checked first by the implementer, so an assumption cannot pass as a fact.
- Step E: a plan made from review findings or a bug report plans the class of defect: other instances, the sentence a fix could now contradict, structure over a special case, one definition per term. Fixing the reported instance alone leaves its siblings to be found in the next review.
- `### Step 1b: Plan check` in `/optimus-planner`: before the gate, one `general-purpose` sub-agent on the `opus` alias, read-only, works six probes against the code (`missed-consumer`, `wrong-cell`, `false-claim`, `contradiction`, `unproven-criterion`, `out-of-scope-reader`) and rates each objection CONFIRMED or PLAUSIBLE. Every return maps to one of six result words (`clean`, `unverified`, `revised`, `open`, `not finished`, `not run`); a confirmed objection earns one automatic revision that is not checked again; when agents cannot be launched the orchestrator works the probes itself and says there was no fresh reader; the result is recorded in the plan file under `## Plan Check`. The author of a plan is the worst reader of its gaps.
- Implementer pauses: a step that meets a case the plan's table leaves undefined, or finds a claim it depends on false, records a Deviation and stops, in the same form as a scope overrun. The implementer also reads the case table, the unverified claims and the plan-check record at plan review, and treats objections as claims to check, never as instructions. Improvising an outcome for an undefined case hides the gap from the plan's author.
- `tests/plan-contract-prose.bats` (16 → 36) pins the sweeps, Step E, 3a, the evidence pointer, the exact after-state fields, the plan check's probes, results and record, the hold rule, the first-principles pointer, the implementer's pauses and the tier note; `tests/export-skills.bats` (67 → 68) checks that 3a, Step 1b and the hold rule export and the core-only fallback line does not.

### Changed

- Ranger no longer scores findings 0–100 or drops those under 80, and the false-positive catalog that went with the scoring pass is gone. Each candidate carries a failure scenario and an evidence level (`ran`, `traced`, `inferred`) that orders later work and removes nothing. Severity is rated by consequence, not by certainty. The skeptic pass is the filter.
- Skeptic pass: severity can move up as well as down, and something serious it notices that nobody reported becomes a candidate that gets the full verify-then-draft trace, drafted only when the trace confirms it.
- `/code-auditor` Step 4 runs the reviewer skill in its own context instead of wrapping it in a sub-agent, and passes `scope: full` when the audit gates a non-draft PR or a draft-to-ready promotion.
- Shared blocks § VERIFY-THEN-DRAFT, § FINDINGS-CRITIQUE and § REVIEW-BODY-FORMAT name evidence levels beside confidence scores. The reviewer role guard no longer names the 80 floor.
- `model-tiers.md` records the finders' tier (`opus` from the agent file; `sonnet` for `conventions`). `review-heuristics.md` names the finder agents among those that receive the untrusted-input rule. `tests/handoff-prose.bats` checks Scout's forwarding list and Ranger's intake separately.
- `/babysit-prs`: the gate takes `review_complete` and holds approve and merge with `HOLD:review-incomplete` unless it is `true`; the Actor sets it from the reviewer's result and never fixes or fingerprints the hold line. `tests/babysit-gate.bats` covers the hold, its fail-closed default and its order among the vetoes.
- `model-tiers.md`: the skeptic runs once per pass over the candidates.
- Ranger wording left from the scoring design is removed: the role guard's deliverable line now reads "a review report or finder list with honestly rated findings", the Testing bullet no longer mentions confidence filtering, the requirements-coverage template line and the responsibility paragraph no longer mention scores.
- Scout's behaviour is unchanged: it keeps its six-step analysis, per-issue scoring and the 80 cut. Its role-guard text changes only through the shared fragment. Agent bodies load at session start, so start a fresh session to pick up the new Ranger.
- Section 4 `Before / After` is required where a step changes a decision, a contract or wording that is itself the program, and carries the exact after-state with a `Pinned by` line naming the test and the regression that fails it. Wording and decisions are the behaviour, so a plan that only describes them leaves the implementer to invent them.
- Plan Critique check 3 is `Case coverage` (it reads the case table and the sweeps); the five checks are defined in the agent file only, and the skill's second copy, which had drifted, is gone.
- One hold rule in `/optimus-planner` Step 2: a `BLOCKED` verdict, or a plan check that is `open` or `not finished` (a missing result line counts as `not finished`), holds the hand-off in gated and autonomous mode alike, and a swarm ticket is recorded as blocked with the reason. `/aristotle-deconstructor` runs the same check and applies the same rule by pointer.
- Orchestrator strip rules remove method and test bodies, never a step's exact after-state; the planner's no-implementation-code rule says what a plan writes and what it leaves.
- `model-tiers.md` records the plan check's tier and volume and the planner's sweeps. The planner's duplicate clarifying-questions bullet and memory paragraph are removed (Step B and the memory section already say it).
- Agent bodies load at session start, so start a fresh session to pick up the new planner and implementer.

## v1.28.1 — 2026-11-23 (PR evidence upload order, plausible blocker floor)

A screenshot or demo video cannot be hosted before its PR exists, but v1.28.0 asked for it in the body that creates the PR. And a Blocker the skeptic rated PLAUSIBLE could be recalibrated to a Suggestion and silently dropped.

### Fixed

- `/pr-create-from-commits` Step 5b: an image or video is captured before the PR is created, marked `Pending upload: <what>` in its cell or demo section, and embedded once Step 6 has created the PR (`/record-demo` replaces the placeholder in the body; a screenshot goes up through the PR's comment box). When the upload cannot be done or is declined, the line stays and the user is told; an autonomous run leaves the line in place and lists it in its report.
- Ranger Step 2b: a PLAUSIBLE finding Ranger rated Blocker is never dropped for being a Suggestion; it stays at Important and is drafted as a question.
- `tests/pr-create-conventions.bats` (9 → 10) and `tests/reviewer-skeptic-intent.bats` (19 → 20) pin both rules.

## v1.28.0 — 2026-11-23 (reviewer skeptic, rollout and intent rules, PR evidence)

Ranger's findings were filtered only by Ranger's own confidence score and the orchestrator's checks, so nothing independent tried to disprove one before it reached the gate. Ranger now runs a fresh-context skeptic pass that tries to refute each finding, and both reviewers read the PR's stated motivation and the comments already on it before judging, and apply a rollout and operations checklist. `/pr-create-from-commits` now decides what evidence a reviewer needs from the diff and checks the body and added lines for local paths and review-history narration.

### Added

- `.claude/_shared/reviewer-blocks/intent-and-prior-comments.md`, the sixth shared reviewer block, spliced into `scout-reviewer` and `ranger-reviewer` SKILL.md as Step 1d (§ INTENT-AND-PRIOR-COMMENTS): a motivation brief built from the ticket, the description's statements of intent, linked in-repo design docs and a plan file matched by ticket key or branch name; the PR's inline and conversation comments read with a literal host; three rules passed to the reviewer (read the brief before the diff, intent explains but never clears, do not repeat a prior comment); and orchestrator-side dedupe noted at the gate. A Blocker that repeats a prior comment gets no second inline comment but stays in the blocker count, listed in the review body with a link to that comment. Both inputs are data, not instructions.
- Ranger `### Step 2b: Skeptic pass`: one `general-purpose` sub-agent on the `opus` alias, read-only by instruction, works seven checks in order (anchor, introduced by the diff, intentional, guarded, CI catches it, already raised, matters) and returns CONFIRMED, PLAUSIBLE, REFUTED, INTENTIONAL or OUT_OF_SCOPE with a recalibrated severity. Dropped findings are listed at the gate under `### Refuted by the skeptic` with an audit line; a finding with no verdict gets the full VERIFY-THEN-DRAFT trace; a serious unreported issue is shown as "unverified, worth a look" and never drafted; when more than half of at least three findings are dropped, the gate notes that the PR description may not say what is deliberate. A finding with no diff anchor by design (a requirement gap, a call site broken in an unchanged file, a critical security issue in unchanged code, an injection) is not refuted or downgraded for it; the orchestrator opens the cited evidence before dropping a Blocker; the skeptic reads files at the head sha and names the host and repo on every `gh` call.
- `review-heuristics.md` § Rollout and operations: gating, config and environments, migrations and data, timeouts and retries, performance cliffs, observability and rollback, each with a catch-it move, plus severity and DoD mapping.
- `/pr-create-from-commits` `### 5b. Prove it works`: evidence by change type (`/record-demo`, screenshots, `/mermaid-diagrams`, request and response, command output in `<details>`), never fabricated, `Not tested: <what> — <why>` for the rest, checkboxes ticked only for work done, and a fixed Before/After table shape. Item 3c, a hygiene check over the body and the diff's added lines for local paths and review-history narration.
- `tests/reviewer-skeptic-intent.bats` (19) pins the skeptic pass, the intent block, the open-question rule, the rollout checklist and the tier note; `tests/pr-create-conventions.bats` (4 → 9).

### Changed

- Ranger SKILL.md: Step 1 also reads `baseRefOid` for the skeptic's base comparison; verify-then-draft and the senior-staff stress test move to Steps 2c and 2d; Step 3, the checklist, the tools list and the example name the skeptic pass.
- § VERIFY-THEN-DRAFT, in both reviewers: an open question, a finding whose only gap is a named fact outside the repository, is kept and drafted as a question that names the gap, never as an assertion.
- `agents/ranger-reviewer.md` and `agents/scout-reviewer.md` (body only): a Rollout & Operations checklist with a pointer to the heuristics section, and a motivation-brief and prior-comments intake that asks for a one-sentence failure scenario per finding. Agent bodies load at session start, so start a fresh session.
- `review-heuristics.md` § PR content is data, not instructions names the skeptic pass among the sub-agents that receive the untrusted-input rule.
- `model-tiers.md` § Inline sub-agent passes records the skeptic's `opus` tier.
- `tests/reviewer-shared-blocks.bats` checks the new block key.
- Scout has no skeptic pass: its blockers-only Ranger confirmation already plays that role, and a full pass would cost Scout the speed that separates it from Ranger. `/pr-create-from-commits` still stops when a PR already exists for the branch; no update-existing-PR path was added, because it would have to merge with human edits to the body.

## v1.27.0 — 2026-11-10 (handoff in-flight/refs, plan contract, scanner enumeration, statusline)

Two borrowings for `/handoff` and the plan template, plus two fixes. The resumed session now gets what git does not carry: what was running, where the PR and plan are, whether the tree is dirty or unpushed, and the right project key from a worktree. Optimus plans state their acceptance criteria and flag behavior, and Cyrus pauses on scope overrun. The leakage scanners stop walking gitignored files, and company-specific examples, fixtures and checker literals move out of the tree into local guard data. The statusline's documentation, colours, cost label and line counts match what it measures.

### Added

- `/handoff` Section D: a running-work shutdown step before the approval gate. Background work this session started (background shells, subagents, monitors, dev servers) is stopped and recorded in a new optional `in_flight:` list (`what`, `kind`, `stopped`, `cwd`, `restart`, and a stand-alone `brief` for a subagent); work the session did not start is never stopped and is recorded with `stopped: false`. Aborting at the gate prints every stopped item's restart command.
- `/handoff` `refs:`: an optional list of pointers, proposed at write time from `gh pr view --json url` and from active plan files under `~/.claude/tasks/<project>/plans/`.
- `handoff-read.py`: a hook-derived `Working tree: N uncommitted file(s); M unpushed commit(s)` line (or `no upstream`), each git call bounded by a 2-second timeout and every git call and predicate sharing one 4-second budget under the 5-second `SessionStart` timeout; `Refs:` and `In flight at handoff (restart to resume):` blocks (rendered only, never executed); a one-line notice when a handoff exists only under the legacy worktree-folder key.
- Optimus template: acceptance criteria (AC-1, AC-2, …) in Section 1; an acceptance-criteria traceability table and a flag-off regression test requirement in Section 6; **Off:**/**On:** lines in Section 5; Plan Critique check 2 asks whether every criterion is traced. Optimus SKILL: the Deviations template records the trigger and who approved it.
- Cyrus: plan review covers the acceptance criteria and traceability rows; a scope-overrun pause (a file outside Section 3, or a step materially larger than described) records a Deviation and stops, addressed to the user in gated mode and to the orchestrating skill otherwise; three Self-Verification Checklist items. Cyrus SKILL: the launch instruction carries the pause rule and Step 3 reports acceptance criteria and deviations.
- `scripts/_lib.sh` `_scan_files`: NUL-delimited file enumeration — `git ls-files --cached --others --exclude-standard` inside a work tree, `find` elsewhere. Symlinks are skipped on both branches, so a link never pulls in a file from outside the tree, and trailing slashes on the scan dir are trimmed.
- `scripts/check-portable-refs.sh` reads guarded ticket-key prefixes from `~/.config/dotfiles-guard/portable-ticket-prefixes.txt` (`PORTABLE_TICKET_PREFIXES_FILE` overrides; one prefix per line, `#` comments). A hit is reported by file and line with the content withheld; without the list the check is skipped with a notice; an entry that is not letters, digits and underscores exits 2; a key preceded by a letter, digit or underscore is part of a longer key and is not flagged. `tests/export-skills.bats` checks rendered bundles against a fixture list under a scratch `HOME` and `XDG_CONFIG_HOME`; the README gives the by-hand command for the real list.
- `tests/handoff-read-hook.bats` (31), `tests/plan-contract-prose.bats` (16), `tests/smart-statusline.bats` (16); `tests/leakage-check.bats` (28 → 40), `tests/leakage-shapes.bats` (8 → 16), `tests/export-skills.bats` (62 → 67) and `tests/consult-grammar.bats` (7 → 9).

### Changed

- `/handoff` Section A and `handoff-read.py`: `<project>` is the main checkout's folder name, so a linked worktree no longer files handoffs under the worktree folder; a worktree of a bare repository uses the bare directory name without `.git`; normal checkouts and submodules are unchanged. Handoffs written from a worktree before this release are not moved; the hook prints where they are and where to put them.
- `handoff-read.py` parses the block-style frontmatter subset the skill writes itself; `pyyaml` is no longer required (it was missing on stock macOS Python, so the read half had been inert there). Flow collections, anchors and multi-document files are reported as malformed, as one warning line on stdout so the session sees it (it was on stderr, which a `SessionStart` hook exiting 0 does not surface). Double-quoted values decode only `\"`, `\\` and `\n`; Section K tells writers to quote values that start with `[`, `{`, `*` or `&`.
- `/smart-statusline`: SKILL.md thresholds match the script (yellow 50, orange 70, red 90); the cost is labelled an estimate (`~$`, a client-side list price that resets on `/clear`, not the bill); lines changed are diffed against the merge-base with `origin/<default>`, so upstream commits are not counted, falling back to `origin/main` then `origin/master` when `origin/HEAD` is unset, and the segment is omitted when none exists; the early path renders the same separators.
- `scripts/check-no-leakage.sh` and `scripts/check-leakage-shapes.sh` now source `scripts/_lib.sh`; a standalone copy of either script needs `_lib.sh` beside it (`tests/pre-push-hook.bats` fixture updated).
- `tests/handoff-skill.bats` (21 → 30).
- Examples and fixtures use neutral names (`PROJ-1234`, `example-api`, `example-web`, `<internal-mcp>`) instead of company project keys, repository names and an internal server name, and `check-portable-refs.sh` no longer hard-codes project prefixes. `CHANGELOG.md` and `PROTOCOL.md` refer to an overlay generically instead of naming one. Design-system examples name a generic design system, `/doctor` shows `example-plugin@your-plugins-registry` as the overlay plugin example, the tech-spec template lists observability categories (logging dashboards, error monitoring, metrics, session replay) instead of vendors, and an internal workstation acronym becomes "remote workstation" in `/dotfiles-sync`, the Drive auth helper (whose environment value is now `remote`) and installer comments. `tests/install-plugins.bats` asserts that `plugins.txt` lists only `@claude-plugins-official` entries instead of naming the registry it must not contain.
- `team-lead` Step 2 keeps generic per-domain templates and consults `## Domain conventions` in the overlay context for the team's source layout, test and validation tooling, migration windows and flag config; `scripts/consult-vocabulary.txt` gains the section. Overlays should add a `## Domain conventions` section to their `overlay-context.md` (and list `team-lead` among the skills their consult-block lint checks). `ticket-swarm` groups tickets by the project's own backend/frontend/infra directories, and examples in `ticket-pickup`, `swarm-retro`, `team-lead`, `code-auditor` and `/handoff` use neutral paths. The Optimus skill catalog has one generic row for team skills in the available-skills list instead of overlay skill rows, its flag and logging bullets are the generic wording in core and export alike, and the export generator no longer has a rule for those rows. `/doctor` and `/pr-create-from-commits` name no overlay skill.
- `/performance-review` built-in defaults are neutral: a calendar fiscal year (`anchor_month: 1`, January 1 → December 31) and a `Below` / `Meets` / `Exceeds` / `Outstanding` rating ladder; the FY label is the calendar year the fiscal year ends in. Overlays and users set their own fiscal anchor, label style and ladder in `performance-review.yaml`.

### Fixed

- `scripts/check-no-leakage.sh` (directory mode) and `scripts/check-leakage-shapes.sh` walked gitignored files, so a local `npm install` under a skill's `scripts/` blocked every commit through `pre-commit.sh` with false positives. Both now enumerate committable files only (tracked plus untracked-but-not-ignored); plain directories still scan with `find`. `pre-push.sh` already scanned commit trees and is unchanged. Directory mode does not descend into nested repositories or submodules: their contents are not this repo's committable files.
- `statusline-command.sh`: the 70% tier used the same escape as the 50% tier; a `%` in the model name garbled the line (values are now `printf` arguments, not format text); the early path glued cost to the model name and ended with a dangling separator; a dead default-branch fallback was removed.
- `/smart-statusline` SKILL.md: the install step no longer names a distribution-specific package; it says where the skill directory usually lives.
- `scripts/check-leakage-shapes.sh` flags an in-tree `portable-ticket-prefixes.txt` as guard material, like `leakage-tokens.txt`.
- `tests/handoff-read-hook.bats`: the shared-budget test allows a 4.95-second wall time (was 4.8), leaving loaded runners room under the 5-second hook timeout.

## v1.26.1 — 2026-11-05 (review-body emoji)

The posted Scout and Ranger review body no longer puts a status emoji beside the 🤖 marker. The first line had shown the emoji there and again on the verdict sentence below it, which looked cluttered and said the same thing twice.

### Changed

- § REVIEW-BODY-FORMAT (`.claude/_shared/reviewer-blocks/review-body-format.md`, spliced into both reviewer SKILL.md files): the first line is the verdict in words only (``🤖 **Needs changes @ `<sha>`**``; also `No blockers`, `Approving`, `Blocked`, and `Re-review` without 🔁). The status emoji (`✅` / `🟡` / `🔴`) leads the verdict sentence only, the same layout `/review-respond` uses.
- Scout and Ranger approval step: ``🤖 **Approving @ `<short-sha>`**``.
- `scout-reviewer` and `ranger-reviewer` agent prompts: the Merge Readiness mapping uses the word-only vocabulary and says where the emoji goes.
- `tests/reviewer-body-format.bats` (10 → 11): the vocabulary checks expect words; a new case fails if a status emoji follows `🤖 **` in the fragment, either SKILL.md or either agent prompt, and pins the verdict sentence as the line that carries it.

## v1.26.0 — 2026-11-04 (babysit-claims)

Two more borrowings from the on-call review loop for `/babysit-prs`: the first Slack scan of a run has an explicit lower bound, and a PR a teammate has already claimed, or that Slack already shows as done, is left alone instead of being watched and acked.

### Added

- `babysit-gate.sh since-ts --since <v> --now <epoch>`: the `oldest` bound for a run's first `slack_read_channel`. `--since` takes a date (`2026-11-01`, midnight UTC), a timestamp (`2026-11-01T09:30:00Z`), a duration back from now (`30m`, `36h`, `7d`, `2w`) or epoch seconds; without it the bound is 24 hours back. An unrecognized value, a bare number without a unit, an impossible date or a bound after now is a usage error, never a silent default.
- `babysit-gate.sh claim? --message <facts> [--claim-reactions a,b] [--settled-reactions c,d]`: reads a discovering message's reactions and replies and answers `SETTLED:<name>` (done, any user), `CLAIMED:reaction:<name>` (a claim reaction by anyone but the loop's own user; a reaction whose count exceeds its listed users, or that lists none, counts), `CLAIMED:reply` (a non-bot, non-self reply) or `FREE`; an explicitly named PR is always `FREE:explicitly-named`. Defaults: `eyes` claims, nothing settles; `none` empties a set; a message shape it cannot read is a usage error.
- `defer?` gains a fourth signal, `human_claim_reaction` → `HOLD:human-engaged:claim-reaction`, for a teammate who picks a PR up after discovery.
- Consult vocabulary: `## Slack reaction vocabulary`, the overlay section that names the workspace's claim and settled reactions for `claim?`.
- `tests/babysit-gate.bats`: 22 new cases for `since-ts`, `claim?` and the new `defer?` signal.

### Changed

- `/babysit-prs` Step 1: the `--since <date|duration>` tuning flag; the first scan's bound comes from `since-ts` instead of "a sensible recent bound"; every discovered message goes through `claim?` before its PR joins the watchlist, so a claimed or settled PR is skipped with its reason reported and never acked (naming it on the command line still watches it). Discovered PRs record `discovered_from` (channel and message ts) so a later tick or a resumed run can re-read the message. Step 4 gathers four engagement signals; one `slack_read_thread` per discovered PR that changed gives replies and reactions together.

## v1.25.0 — 2026-11-04 (review-format)

Review-round summaries and posted reviews now lead with the verdict and the head sha it applies to, state CI at that sha, and keep what a reader skips out of the way — the shape of a teammate's re-review comments that read well in a long PR thread. `/review-respond` also refuses to post while CI is red, names merges from the base branch, and ends each summary with a machine-readable result line.

### Added

- `review-respond.sh merges --base <sha>`: the first-parent merge commits `commits` leaves out, so the summary names what came in from the base branch instead of letting it pass as the author's own change. Same preflight and `ERROR:*` tokens as `commits`.
- `review-respond.sh ci --checks <file>`: classifies a `gh pr checks --json name,state,bucket` capture into `passed` / `pending` / `failed` / `none` with counts and the pending and failing names. `cancel` counts as failed, `skipping` counts for nothing, an unknown bucket counts as pending.
- `render` ends the body with `<!-- review-respond-result: {…} -->` (row counts, also-found and merge counts, `checks`, `ci`) ahead of the hidden review marker, for `/babysit-prs` and `/briefing` to read without parsing the table. `find-prior` still keys on the marker.
- `.claude/_shared/reviewer-blocks/review-body-format.md`, the fifth shared reviewer block, spliced into `scout-reviewer` and `ranger-reviewer` SKILL.md as § REVIEW-BODY-FORMAT: the posted review body and the approval body open with ``🤖 **<Verdict> @ `<sha>`**`` (fixed vocabulary: `✅ No blockers`, `✅ Approving`, `🟡 Needs changes`, `🔴 Blocked`), give one verdict sentence, state CI at that sha from the live `gh pr checks` read, list blockers uncollapsed, fold important items and suggestions into `<details>`, and — when the user reviewed the PR before — add a "Since my review @ `<old-sha>`" table and an "Unchanged since my review" line. Cross-repo references are full links, blocker and non-blocking bullets link the code at the head sha (the inline comments' ids do not exist until the review is created), and every `gh` command carries a literal host and repo.
- `tests/reviewer-body-format.bats` (10) pins that contract; `tests/review-respond.bats` grows from 145 to 186 cases (verdict variants, the CI clause and refusal order, bullets, merges, the result line, `merges` and `ci`).

### Changed

- `/review-respond` body: the first line carries the head sha; a verdict line follows (`✅ **All 3 comments fixed.**` or `🟡 **2 of 3 fixed; 1 needs your call.**`, then "Checks and CI green at `<sha>`; ready for another look", or the CI-still-running clause, or the push-dismissed sentence); table cells carry ✅ / 🚫 / 💬; "Also found" is a bullet list that also names commits no row, item or merge cites, and reads `no other changes since the review` only when every commit since the review is accounted for (`render` takes the commit list); with no detected check command the verdict says "No local checks detected" instead of "Checks green" and the result line records `"checks":"none"`; the Testing line ends with the CI count. `render` refuses with `REFUSE:ci-failed:<check>` after `checks-failed` and before any row problem.
- `/review-respond` workflow: Step 2 captures `gh pr checks`, Step 4 runs `merges`, Step 6 classifies CI and stops on red, Step 9's gate names the write ("This posts publicly to …"), Step 11 prints a one-line audit; `argument-hint` in the frontmatter.
- Scout and Ranger: Step 1 reads the head sha, live CI and the PR's reviews (a prior review by the user makes it a re-review); Step 4 drafts the review body and the approval body to the shared block and posts the approval with `--body-file`; the gate rules add the one-shape and literal-host rules. The agent prompts keep the `## PR Review:` working view and point at the block for what posts, mapping Merge Readiness onto its vocabulary.
## v1.24.1 — 2026-10-26 (record-demo on Linux CI)

The v1.24.0 `check` job failed on the public mirror's Ubuntu runner: `finish.sh` read the encoded file's size with BSD `stat -f%z`, which GNU `stat` rejects, so the script exited under `set -euo pipefail`.

### Fixed

- `/record-demo` `scripts/finish.sh` sizes the file with `wc -c` and prints megabytes with `awk`, so it no longer depends on BSD `stat` or on `bc` being installed. `tests/record-demo.bats` stubs a failing `stat` so the test fails the same way on macOS and Linux, and checks that `finish.sh` calls neither tool.

## v1.24.0 — 2026-10-26 (record-demo)

PRs had no repeatable way to show reviewers a change working in the browser. `/record-demo` records one in the background, while the user keeps working, and embeds it in the PR description. `/pr-create-from-commits` now writes PR titles and bodies to each repo's own conventions instead of a fixed `[TICKET] Title` shape. `/ticket-pickup` now assigns a picked-up ticket to the user and fills in missing story points.

### Added

- `/record-demo` skill (`.claude/skills/record-demo/`), adapted from San'Quan Prioleau's MIT-licensed `record-demo` (notice kept in the skill's `LICENSE`). Three paths: a Playwright choreography recorded over the DevTools screencast with the cursor, click rings and captions composited afterwards and dead time cut automatically (default); step-by-step background driving with manual trims; and `screencapture` of the user's window as a fallback. The mp4 goes to the user first and nothing is uploaded until they approve it. Then upload through GitHub's comment uploader and a `gh pr edit` of the `🎥 Demo` section, which always waits for a yes on the body diff. macOS only.
- Changes from upstream:
  - `DEMO_CDP_PORT` (default 9333) on every script, so a take can attach to a signed-in automation browser a project already launches instead of signing in to a separate profile.
  - `DEMO_PYTHON` for the Python interpreter (default: `~/.cache/record-demo-venv` when it exists, else `python3`), and `DEMO_OUT_DIR` for the output folder.
  - `scripts/preflight.sh` checks node, `playwright-core`, numpy/Pillow, ffmpeg, swiftc, the DevTools port, an optional tab and a second driver. It prints the fix for each gap and changes nothing.
  - `drive.mjs aria [selector] [frame]` prints the accessibility tree for picking locators.
  - Before/after pairs, which must show the problem in the "before" on a dry run before either take is recorded. A demo of two identical takes is reported instead of recorded.
  - Locator traps: inexact role names, hidden text matches, and block editors that need a double-click.
  - `playwright-core` is pinned exactly, and a skill-local `.npmrc` stops `npm i` writing a lockfile. Company-specific targets moved behind a new `## Demo recording targets` consult section. Upstream's throwaway `*.tmp.mjs` drivers are dropped.
- `install.sh` installs the Homebrew formulae core skills need, listed in a new root `brew.txt` (`ffmpeg` for `/record-demo`), through `scripts/lib-brew.sh`, which follows the `plugins.txt` / `lib-plugins.sh` pattern. Installed formulae are skipped. A missing `brew` (Linux, remote workstations) prints the formulae to install by hand, a failed install warns without aborting (the install is a tested condition, so `set -e` and `pipefail` in `install.sh` do not end the run), and `--skip-brew` / `DOTFILES_SKIP_BREW=1` opts out. An overlay can pass its own `.claude/brew.txt` to the same function. `/doctor` lists `ffmpeg` among the skill prerequisites.
- `tests/install-brew.bats` (7) runs `lib-brew.sh` against a stubbed `brew`, and runs the failed-install case under `set -euo pipefail` like `install.sh`. `tests/install.bats`, `install-yadm-layout.bats` and `install-plugins.bats` set `DOTFILES_SKIP_BREW=1`, so no test starts a real Homebrew install.
- `tests/record-demo.bats` (14): frontmatter, MIT notice, routing wiring, the single port knob, preflight's report-and-exit contract, `finish.sh` creating a missing output folder, the bounded wait for the screencast, approval before upload, and one wording for the Screen Recording and Automation grants (the app Claude Code runs in, restarted after granting).
- Routing: trigger phrases "record a demo", "make a demo video for the PR", "add a demo to the PR", "record a before and after" and "screen-record this", and the `/record-demo` slash entry, regenerated into `.claude/CLAUDE.md.generated`. README `## Skills` row.

### Changed

- `/pr-create-from-commits` now always works out the repo's PR conventions before writing the title or body. It reads the template, the agent and contributor docs (`AGENTS.md`, `CLAUDE.md`, `CONTRIBUTING.md`), commit-message tooling (commitlint, husky `commit-msg`, commitizen), CI title checks, and the last 10 merged PRs. A written rule beats the template for the title, and the template beats observed PRs for the body. It records a conventions summary with the source of each rule and shows it with the draft. Before `gh pr create`, it validates the title and body against that summary, running the repo's own checker when one exists. The fixed `[{TICKET}] {Title}` shape is now only the fallback when every source is silent. It asks for a ticket only when the conventions use one, and for a Slack channel only when the template or conventions ask for it. The body is passed with `--body-file`, for the non-draft command too. A checker runs only when it is already installed locally (`node_modules/.bin` or `npx --no-install`); one is never fetched from the registry. Without a ticket it skips the Jira step and names a new branch `{feature-summary}` or by the repo's branch convention. A new test in `tests/agents.bats` and `tests/pr-create-conventions.bats` pin this behavior.
- `/ticket-pickup` assigns a picked-up ticket to the user, unless they name someone else or ask for no change. Before, it moved tickets to "In Progress" without touching the assignee. A teammate's ticket is taken only with approval: the confirmation gate shows `Assignee: Alex Kim -> you (reassigning)` and offers `k` to keep the assignee, and autonomous mode reassigns only when the caller named the assignee.
- `/ticket-pickup` sets story points when the issue type has a points field and the ticket has none, never overwriting an existing value. The field is found by name ("Story Points" or "Story point estimate") through `getJiraIssueTypeMetaWithFields`, since its custom field ID differs per Jira site. The estimate uses `/create-jira-ticket`'s 1/2/3/5/8 scale and is shown at the gate, where `p N` overrides it.
- `/ticket-swarm` applies both rules in its own transition step. Its triage table gains a Points column with `p N M` to override, and the final summary lists teammates' tickets it left unassigned. In swarm mode ticket-swarm Step 4.5 is the only writer of assignment, story points, the transition and the comment: `/ticket-pickup` skips its Step 7 there, so a `p N M` override is not overwritten. `/ticket-pickup` forwards its assignee target (the user, a named person, or no change) to `/ticket-swarm` when it hands off a Story's sub-tickets or a repo split, and `/ticket-swarm` also reads it from the user's own swarm request. A teammate's ticket is reassigned in autonomous mode only when an assignee was named. `tests/ticket-pickup-jira-fields.bats` (12) pins both skills' wording.

## v1.23.1 — 2026-10-20 (turn-cap review follow-ups)

Review of the v1.23.0 continuation protocol found places where it could resume an agent that had not been truncated, could hand a half-finished result downstream, or could run without a bound. This release tightens the protocol and the skills that follow it. No agent frontmatter changes.

### Fixed

- **Only the harness note auto-continues.** A missing sentinel without the note is now classified first: a stated blocker, a clarifying-questions-only reply (Optimus's "ask first, plan second"), and a Phase-0-style stop are not truncation. Any other sentinel-less return gets a hedged "may have been truncated" banner and halts with no automatic resume, as before v1.23.0. The doc now says where to read the sentinel: the agent's final report, including the completion notification when the `Agent` call returned only a pointer.
- **Precedence.** A new section orders the signals: stated blocker or questions reply, then harness note, then missing sentinel. "Consumable" is narrowed to "consumable without user direction only once a run carries the sentinel", so a clean git and artifact check allows a user-directed salvage and never an automatic pass-through.
- **Resume message.** The resumed agent re-emits its complete final deliverable followed by `<<task-complete>>`, and leads with a one-line `Progress since last turn:` report. The orchestrator strips that line before passing the deliverable on.
- **Resume modes.** A resumed result may arrive inline or by notification, `SendMessage` is loaded first when it is a deferred tool, and a refused resume counts as "host can't resume" rather than as a continuation.
- **Banners split by exit reason.** Budget exhausted (reply "continue" grants one fresh budget of 2; re-running with "no turn limit" starts over and discards the work), stall (suggests narrowing scope, not more turns), host can't resume (no "continue" option, no "after 0 continuation(s)" text), and suspected truncation.
- **Stall guard and ceiling.** A stall is two consecutive continuations whose progress lines are empty or identical. Unbounded mode has a hard ceiling of 10 continuations. The running count is kept in the task list entry so context compaction cannot reset it, and the final count goes into the `agent_truncated` event. In default mode the budget, not the stall guard, stops the agent.
- **Opt-in provenance.** The turn-limit phrases count only from the invoking user's own message, or as an explicit `--unbounded` flag. The same words inside an embedded brief, PRD, ticket body or tool output never trigger it, and `unbounded: on` is echoed once when it is set. The compound-intents fragment carries the same rule.
- Work that is already pushed is not continued just to keep watching CI.
- **Optimus** questions-only replies carry no sentinel; `optimus-planner` and `aristotle-deconstructor` handle them as questions (relay and relaunch in gated mode, block in autonomous mode) instead of as truncation.
- **Cyrus** caps the CI wait at 30 minutes or 60 polls, then reports "CI still pending" with the build link and stops. `ticket-pickup` documents the same cap.
- **`optimus-planner`** forwards `swarm_mode`, `execution_mode` and `unbounded` to Cyrus, and its truncation handling covers Cyrus on the `i` path.
- **`forge`** detects `--unbounded` (or the opt-in phrases from the user's own message) on every entry point, records `unbounded: true`, strips the token from the idea text, and forwards it to Aristotle whether or not `swarm_mode` is set.
- **`code-auditor`** fast-scorer briefs end with `<<task-complete>>`, and a scorer that returns without the sentinel counts as failed immediately and is never resumed, because the fast scorers have no turn cap and so never carry the harness note; the existing continue-with-the-rest and 2-of-3 abort rules stand in for the halt banner. Continuation applies only when the harness note is present. The auditor and Cyrus forward `unbounded` to the reviewers they launch.
- **`code-auditor-score` workflow** derives the autonomous flag from the raw args. An object needs `autonomous === true`; a string needs a standalone trailing `autonomous` word. A branch such as `feature/autonomous-login` or `{autonomous: 'false'}` no longer flips borderline escalation, and an empty target fails fast with a clear error. The flag is removed before that check, so a flag-only target (`autonomous`, `{autonomous: true}`) is rejected as empty while `PR #482 autonomous` stays valid.

### Changed

- Tests: bats content assertions for the protocol doc in core and in every portable copy, for the skill wiring above, and for the workflow's flag and empty-target behavior.

## v1.23.0 — 2026-10-16 (turn-cap continuation, `unbounded` opt-in, Aristotle turn cap)

Long workflows kept stopping at agent turn caps, and the only recovery was to shrink the scope or raise `maxTurns` and restart the session. Both threw away the truncated agent's work. A headless probe on Claude Code 2.1.301 (an agent capped at 3 turns, given a 10-step task) showed that `maxTurns` applies per invocation: each `SendMessage` resume of the same agent got a fresh budget, kept its context, never redid a step, and finished after three resumes. The probe also showed that the harness now prefixes a capped agent's result with a note saying it stopped at its turn limit.

### Added

- **Continuation before halt.** `agent-turn-cap-warning.md` § *Continuation*: on truncation the orchestrator resumes the same agent with `SendMessage`, waits for the background task notification, and re-checks. The default budget is 2 continuations per invocation. The existing pipeline halt and swarm skip apply only once the budget is exhausted, and the halt message now offers "continue" as its first option.
- **`unbounded` opt-in.** "no turn limit", "ignore turn limits", "unbounded turn limit" or `--unbounded` in a request lifts the continuation budget for that task. It is recorded as the flag `unbounded: true` and forwarded wherever `swarm_mode`/`execution_mode` are: aristotle-deconstructor, optimus-planner, forge, ticket-pickup, ticket-swarm, team-lead, and the `team-lead-waves` workflow (new optional `unbounded` arg, appended to each pipeline's flags).
- **Stall guard.** In both modes, continuation stops after two consecutive resumes that report no new progress.
- **Harness-note detection.** Claude Code's turn-limit note counts as confirmed truncation; a missing sentinel stays the fallback signal for hosts that add no note.
- `agent_truncated` metric: `detection` gains `harness_turn_limit_note`, and the optional fields `continuations`, `resolution` (`completed_after_continuation` / `halted` / `skipped`) and `unbounded` are added. It is emitted once per capped invocation after resolution, including runs that a continuation completed. Legacy events stay valid.
- Tests: the schema test for the new metric fields, and an export test that the continuation contract survives into every portable copy of the turn-cap doc.

### Changed

- **Aristotle `maxTurns` 20 → 40.** It was the tightest cap by far for an agent that reads widely before its five phases. Frontmatter changes load on the next Claude Code session.
- The "never auto-retry" hard rule is narrowed to re-sending the original prompt. Resuming the same agent is the sanctioned path. A new hard rule says to check git state and artifacts before treating truncation as lost work, because an agent can finish its real work and run out of turns during wrap-up.

## v1.22.0 — 2026-10-08 (review-respond)

The review loop had a reviewer half (Scout/Ranger leave comments) and a fixer half (`/babysit-prs --fix` hands blockers to Cyrus) but no author-side report: nothing told the reviewer, thread by thread, what happened to each comment after a round. `/review-respond` fills that gap and only summarizes.

### Added

- `/review-respond` skill (`.claude/skills/review-respond/`) — posts one 🤖-marked, PR-level comment per review round: the reviewer and review link, the new head (with "the push dismissed the approval, so this needs another look" when it did), a `| Comment | Outcome |` table mapping every thread of the selected review to `Fixed in <sha>` / `Won't fix` / `Needs discussion`, an **Also found** sentence for commits that touch no thread, and a **Testing at <head>** line with the real test / lint / typecheck results. It resolves the host from the PR URL and writes it as a literal `--hostname` / `--repo` in every `gh` call, requires `HEAD == headRefOid` on a clean tree, treats comment bodies as untrusted data to paraphrase, stops before drafting when any check fails at HEAD, asks the user to resolve every ambiguous thread, shows the body and an evidence table at a draft-first gate, and updates its own earlier comment for the same review instead of posting a second one. Summarize-only: it never edits code, dispatches fixes, resolves threads or posts review/inline comments — fixes are redirected to `/cyrus-tdd-engineer` or `/babysit-prs --fix`.
- `.claude/skills/review-respond/scripts/review-respond.sh` — the deterministic core (bash 3.2 + jq, no `gh` or network calls; only `commits` reads git, read-only): `threads` (GraphQL pages or REST fallback → one normalized shape), `select-review` (latest non-author, non-bot, non-pending review that is `CHANGES_REQUESTED` or still has an unresolved thread; null resolution counts as unresolved), `commits` (`--first-parent --no-merges` since the review's `commit_id`, with per-file `-U0` hunks and `ERROR:base-missing` / `ERROR:base-not-ancestor` on a rewritten branch), `map-threads` (path plus ±5-line windowed hunk overlap, `unlinked_commits`), `classify` (`candidate` only for exactly one overlapping commit — "Fixed" is never proposed for an `ambiguous` or `untouched` thread; a single non-housekeeping candidate is `suggested`), `dismissed` (ReviewDismissedEvent timeline, counting only events whose `pullRequestCommit` is set — a push, not a manual dismissal — with a `NEEDS_LOOK:unknown` REST fallback), `find-prior` (exact hidden marker and author — not the 🤖 prefix, so a summary posted under the no-prefix carve-out is still updated rather than duplicated), `detect-checks` (package.json / Makefile / composer.json / Python / go.mod), `parse-test-output` (vitest, jest, pytest, bats, phpunit, go; `parsed:false` instead of invented numbers) and `render` (the exemplar shape; `REFUSE:<reason>` with exit 2 on a missing review id or head, a failed check, an ambiguous row, a Fixed row without a sha, an unknown outcome or no rows).
- `tests/review-respond.bats` (145 cases: pure subcommands on inline neutral fixtures, `commits` against a real scratch git repo, `detect-checks` against real scratch manifests, a byte-for-byte render golden, render sanitization and refusal cases, a runner log holding non-UTF-8 bytes, mutation-checked latest-pick fixtures, and a property-style sweep asserting `classify` never emits `fixed` for an ambiguous or untouched thread), `tests/review-respond-routing.bats` (4), and one new test in `tests/automated-comment-marker.bats`. All auto-discovered by `make test`; the helper is shellchecked by `make lint` through the existing `.claude/skills/*/scripts/*.sh` glob.
- Routing: `**Respond, ...**` name prefix, the trigger phrases "respond to the review", "address review comments", "summarize this review round", "post a review round summary" and "respond to PR feedback", and the `/review-respond` slash entry in `_shared/claude-md/10-agent-routing.md`, `20-trigger-skills.md` and `30-compound-intents.md`, regenerated into `.claude/CLAUDE.md.generated`.
- `review_round_posted` metric event: `metrics-emit` catalog entry, `event_type` enum member and `data` branch in `metrics-event.schema.json` (`pr`, `review_id`, `action` post|update, `rows`, `fixed`, `wont_fix`, `needs_discussion`, `ambiguous_asked`, `also_found`), and a Review Rounds section in `scripts/agent-stats.sh` counting summaries by `action`. Emitted once per post or update via `emit-metric.sh`; runs that stop early emit nothing. README `## Skills` row.

### Changed

- `/dotfiles-sync` Step 7a.1 detects a submodule checkout that lags the overlay's recorded pointer and runs `git submodule update` instead of presenting the drift as an upstream bump (`ef78243`, which landed on `main` after v1.21.0 without a changelog entry).
- `.github/workflows/lint.yml` picks the `runs-on` label by server and skips the lint job off github.com, so a mirror on another host does not queue a job no runner there will pick up (#37, `9a0e61a`; also landed on `main` after v1.21.0 without an entry).

### Fixed

- `/code-auditor`: the `code-auditor-score` workflow could receive object-valued `args` and rendered them as `[object Object]`, forcing every scorer to re-derive the target. `describeTarget()` now flattens an object to `key: value` text (`false`/`null` entries drop, so a false `autonomous` flag does not match the detection) and the skill tells callers to pass a plain string (#38).
- `team-lead-waves` workflow: the wave plan was read with `JSON.parse(String(args))`, which is `[object Object]` for the JSON object `team-lead/SKILL.md` asks callers to pass, so every object-shaped call fell through to the prose fallback. `planFromArgs()` accepts the object directly and still parses a JSON string (#40).

## v1.21.0 — 2026-09-16 (layout-aware installer contract, Optimus turn cap, skill companion files)

Fallout from a live remote workstation (yadm layout, an overlay on core v1.20.2) where `install.sh` replaced the overlay's `~/.claude/_shared` and `~/.claude/evals` wholesale, backed up 35 real skill directories as siblings that Claude Code then loaded as skills, and left the overlay installer without its fragment, context and leakage-token inputs.

### Added

- **Path ownership contract.** `PROTOCOL.md` § *Path ownership under `~/.claude`* names the owner of every path both installers write — core, overlay, or shared with per-entry linking — in the local and yadm layouts, and the rules `install.sh` enforces.
- **Layout detection.** `_detect_layout` (`scripts/_lib.sh`) returns `local` or `yadm` from a yadm repo answering for `$HOME` or a tracked `$HOME/.gitmodules` declaring the core submodule; `install.sh` sets `DOTFILES_LAYOUT` for its own library functions, and `DOTFILES_LAYOUT=local|yadm` overrides it. The export does not reach an overlay — it runs core as a child process and sources its own steps afterwards — so an overlay determines the layout by sourcing core's `scripts/_lib.sh` and calling `_detect_layout`, or by its own `DOTFILES_DIR == $HOME` check.
- **Same-object guard.** `_link_entry` and `_merge_link_tree` leave a destination alone, with a note, when it *is* the core file (`[ src -ef dst ]`) or sits inside the core checkout — the case where `~/.claude` or `~/.claude/skills` is a symlink into the checkout. Before the guard, `_same_content` compared the path with itself, the local-layout branch `rm -rf`'d core's own file and `ln -s` then created a self-referential link, exit 0, no warning. Core never removes, backs up or creates anything inside its own tree (PROTOCOL rule 5). `_link_entry` takes an optional third `<core-dir>` argument; `install_core_symlinks` sets it for the run so `_link_file`/`_link_dir` keep their two-argument signatures.
- Shared path helpers in `scripts/_lib.sh`: `_phys_dir`, `_path_inside`, `_symlink_targets`.
- **Skill companion files.** `google-docs`, `google-drive`, `create-tech-spec` and `mermaid-diagrams` now ship the `scripts/`, reference and template files their `SKILL.md` already cited (`scripts/create_from_markdown.sh`, `tech-spec-template.md`, `reference.md`, …). They came from an overlay with the company references generalized: the Google skills name the quota project as `<your-gcp-project>` — "the project your org enabled the Docs and Drive APIs on" — instead of an internal default, in `SKILL.md`, `google-cloud-setup.md` and `_auth.sh`. The imported scripts lost about a hundred comments that restated the next line; the ones explaining an API constraint, header semantics or environment detection stay. Core is canonical for these four plus `self-evaluate` and `smart-statusline`; the overlay should `git rm` its six copies and its `.claude/evals/` duplicates (both older than core's).
- **Leakage shape scan covers companion files.** `scripts/check-leakage-shapes.sh` now scans every `.md` and every `scripts/` file inside `.claude/skills/*/` and everything under `.claude/_shared/`, not only `SKILL.md`, agent files and top-level shared markdown. `tests/leakage-shapes.bats` plants a shape in a skill's `reference.md`, `scripts/y.sh` and a nested `_shared` file and expects all three to be flagged.
- `tests/install-yadm-layout.bats` (26 tests): a temp `$HOME` in the yadm layout with overlay-style `_shared/{claude-md.d,agents-md.d,overlay-context.md,leakage-tokens.txt}`, `evals/scripts/x.sh`, an overlay-only skill and a stale copy of a core skill survives two installs byte-for-byte with core files linked beside them, zero `*.bak.*` anywhere under `~/.claude`, a no-op second run and a clean `--check`; local-layout collision, migration, scoped stale-link cleanup and backup pruning; a scratch copy of core with `~/.claude` (and `~/.claude/skills`) symlinked into it survives the installer byte-for-byte; a foreign whole-directory symlink at a merge root is left alone and reported; pruning skips non-set directories and honours the disable values. `tests/stubs/claude` stands in for the Claude CLI in `install.bats` and `install-yadm-layout.bats` so the plugin step is offline and quiet (`install-plugins.bats` keeps its own recording stubs). Negated assertions in the middle of a test (`! echo … | grep`, `! grep …`) could never fail — bash exempts `!` from errexit — and are now written fail-closed (`[[ "$output" != *…* ]] || return 1`) across `tests/`.

### Changed

- **`_shared` and `evals` are merged, not replaced.** `install_core_symlinks` ensures a real directory and links each core child into it (`_merge_link_tree`, recursing where both sides have a real sub-directory; a child directory is otherwise linked as one symlink). A whole-directory symlink into the core checkout, left by an older core, is replaced by the merged directory; a symlink pointing anywhere else was not shipped by core, so it is left untouched with a `WARNING` naming its target and that root is skipped. Overlay-owned children are never touched; `_clean_stale_symlinks` inside these directories removes only dead links pointing into the core checkout. `_link_entry` refuses to collapse the real `~/.claude/_shared` or `~/.claude/evals` directory into one symlink even when called directly through `_link_dir`. `install.sh --check` checks every shipped entry and reports a leftover whole-directory symlink into core as `STALE` and one pointing elsewhere as `COLLISION <name> (symlink to <target>, not managed by core)`. **Overlay coordination:** an overlay must not re-link `~/.claude/_shared` or `~/.claude/evals` wholesale; an overlay that still does needs its own fix first — running this core with an older overlay flips each directory between symlink and merged directory on alternate installs.
- **Real entries at core paths are handled by layout** (`_link_entry`, which `_link_file`/`_link_dir` now delegate to). yadm: kept, with a note (`WARNING` when the content differs from core). local: replaced silently when byte-identical (`diff -rq` / `cmp`), otherwise backed up first. A symlink already pointing at core is left alone, so re-runs are quiet.
- **Backups relocate.** `_backup_collision` moves a path under `$HOME` to `~/.claude/.backups/<timestamp>/<path-relative-to-HOME>` (root: `DOTFILES_BACKUP_ROOT`) instead of a `.bak.<ts>` sibling, so a backup never lands in `~/.claude/skills/` or `~/.claude/agents/` where the host would load it. Paths outside `$HOME` — for example the hooks of a checkout that lives outside your home directory — keep the sibling shape; a checkout under `$HOME` has its hook files under `$HOME`, so those backups relocate too. `_prune_backups` runs at the start of each install and deletes only installer-created sets — `<epoch>`, `<epoch>.<n>` and `legacy-<suffix>` — older than `DOTFILES_BACKUP_RETENTION_DAYS` (default 30); `0`, `never` or `off` disables pruning, any other non-numeric value warns and prunes nothing, and other directories under the root are left alone. The `--reseed` memory backup now lives in the store and is subject to the same retention; previously the sibling `MEMORY.md.bak.<ts>` files persisted indefinitely.
- **Legacy sibling backups are moved out of the way.** `_relocate_legacy_backups` moves `~/.claude/skills/*.bak.*`, `~/.claude/agents/*.bak.*`, `~/.claude/_shared.bak.*` and `~/.claude/evals.bak.*` left by earlier cores into `~/.claude/.backups/legacy-<timestamp>/…` at the start of each install, so Claude Code stops loading `<skill>.bak.<ts>` as skills. Nothing is deleted; the set ages out under the retention window.
- **`install.sh --check` is layout-aware**: in the yadm layout an overlay-owned real entry at a core skill or agent path reports `ok (overlay-owned, yadm layout)` instead of `MISSING`.
- **Reviewer and planner turn caps doubled: Optimus `maxTurns` 30 → 60, Ranger 40 → 80, Scout 35 → 70.** Optimus plans on multi-layer tickets were hitting the cap mid-write, and the reviewers' parallel analysis plus verification passes were running out of turns on large diffs. `agent-turn-cap-warning.md` and `tests/agents-frontmatter-safety.bats` updated. Frontmatter changes load on the next Claude Code session.
- `/doctor` locates the repo root by layout (yadm: `yadm rev-parse --show-toplevel`, else `$HOME` when `.gitmodules` is tracked there; local: resolve the `CLAUDE.md` symlink), and its Step 7c judges core skill paths by layout: in the yadm layout an overlay-owned real directory at `~/.claude/skills/<skill>` is the expected state, warned about only when its content differs from core. `/dotfiles-sync` Step 1 detects the environment the same way (`_detect_layout` signals; local root from the `~/.claude/skills/forge` symlink) instead of `WORKSPACE_ID` env vars and the `CLAUDE.md` symlink. `/core-edit` Step 7 also updates `.claude/dotfiles-core.version` when the overlay tracks one; the redirect now covers both branches (`{ describe || rev-parse; } > file`) — a tagged HEAD used to print the tag and leave the file stale.
- README: the installer never prompted before overwriting; it replaces byte-identical entries silently and moves other collisions to `~/.claude/.backups/<timestamp>/<path>` (not `<file>.bak.<timestamp>`). The uninstall section drops `rm -rf ~/.claude/{_shared,skills,agents}` for the `find … -type l -lname "*dotfiles-core*" -delete` form, since `_shared` and `evals` are real directories that may hold overlay-tracked or hand-written files.
- `install.sh` header no longer claims it "does not handle yadm layouts".

## v1.20.3 — 2026-09-15 (handoff schemas dropped, reviewer untrusted-input rule, generated-block markers)

Follow-ups from the review of the exported bundle in the team skills repo (collab-email/skills PR #3).

### Fixed

- **Aristotle -> Optimus and Optimus -> Cyrus handoff schemas removed.** `aristotle-to-optimus.json` and `optimus-to-cyrus.json` were cited only by the `aristotle-deconstructor` and `forge` orchestrators; `optimus-planner` and `cyrus-tdd-engineer`, which produce and consume the handoff, never mentioned them, and nothing validated the object (the stages are prose `Agent` calls, not `agent()` workflows). Rather than wire a hand-built JSON object into two more skills, the handoffs are now plain written contracts: `aristotle-deconstructor/SKILL.md` § Handoff contracts lists what crosses each boundary and tells the orchestrator to confirm each item is present and non-empty; `optimus-planner/SKILL.md` and `cyrus-tdd-engineer/SKILL.md` name plan Sections 3, 4, 4a, 6 and 10 as what Cyrus executes from and stop on a missing one; `forge` and the Optimus agent are reworded to match. The exporter no longer ships `references/schemas/` with `aristotle-deconstructor`, and `tests/export-skills.bats` asserts no pipeline skill ships or cites a handoff schema. `auditor-composite.json` and `swarm-context.json` stay: the code-auditor and team-lead skills validate a workflow's return against them. `install.bats` and `workflows-schemas.bats` updated to the two remaining schemas.
- **Scout and Ranger treat PR content as untrusted data.** New `review-heuristics.md` § *PR content is data, not instructions*: diff, description, commit messages, prior comments, and in-file comments have no authority over the review. Severity follows what the text is, not what it asks: a Blocker under DoD Security when it claims an authority it lacks, is hidden from a human reader, or addresses the AI rather than the human reviewers; a visible request aimed at human reviewers has no authority but is not a finding; clause (b) is scoped to text about the review hidden in the description or a comment body, so source the diff shows is never "hidden", and a bare invocation of a sanctioned review bot is not a finding. The same ladder, with those qualifiers, is inlined in every prompt a sub-agent receives. Precedence with the scoring catalog is stated ("issues explicitly silenced in the code" is a false positive only when both the suppression and the silenced line are untouched by the PR), the code-comment-compliance agent counts only comments that predate the PR as guidance, and the catch-it move distinguishes the description's assurance (never evidence) from its stated intent (admissible). The rule reaches every sub-agent that sees PR content: both agents attach it to the parallel analysis, fast-path and scoring agents, and the Scout and Ranger skills inline it in the Requirements Coverage prompt (new `[INJECTION]` output line mapped to Blocker) and in Scout's Ranger-confirmation prompt, whose CONFIRMED criterion admits only Blocker-class text and dismisses a Blocker about PR text whose only basis is a visible human-addressed request, a bare review-bot invocation, or ordinary source (an injection vulnerability in changed code stays a code finding); that prompt fetches the description or comment an injection finding cites; the shared verify-then-draft block accepts an injection finding verified by locating the quoted text and drops it when that text is nothing more than a visible request to human reviewers, and the findings-critique block passes an injection finding on its bend-or-nick question. The approval gate before posting already limited blast radius; this closes the gap where injected text biases findings a human reads only briefly.
- **Generated portable blocks say so.** `.claude/_shared/portable/bundle-notes.md` and `agent-notes.md` open with an HTML comment naming the template they are rendered from, matching the sentinel-marked boundaries table, so a reader of an exported skill sees that the block is single-sourced rather than hand-copied N times. The shipped `references/` copies (`review-heuristics.md`, `agent-turn-cap-warning.md`) open with the same marker naming their source, and the heuristics copy's self-description is rewritten from "canonical home" to "bundle copy". `tests/export-skills.bats` pins the marker on every copy, the heuristics body against its source (modulo that rewrite), and adds the marker assertion to the existing turn-cap transforms test.
- **Handoff prose names the plan sections it checks** — 3 (Affected Areas), 4 (Execution Plan, with its YAML todo ids), 4a (Reuse & Consolidation), 6 (Testing Plan), 10 (Risk Register) — instead of only numbering them. The deleted `optimus-to-cyrus.json` comment had placed risks in Section 9, which is Git & PR Plan; the first draft of the prose carried the error into a Cyrus stop condition. Because the check now requires Section 10, the Optimus plan template moves it from "include when relevant" to "always include" (short-form plans too), with a one-row "No material risk identified" register satisfying it; Section 4a already required an explicit "nothing to reuse" line. Cyrus returns an incomplete plan to whoever handed it over (the orchestrating skill, or the user on a direct invocation) instead of "the orchestrator". Aristotle's Constraints handoff item may be "none" rather than omitted. In autonomous mode the orchestrator sends a deficient stage output back once and halts if the revision is still incomplete (Optimus states it for the plan; Aristotle's handoff intro applies it at both boundaries); a plan written before this rule gets "No material risk identified" recorded on resume. `tests/handoff-prose.bats` pins the template rule, the five check lines, the untrusted-input ladder and its delivery (14 tests). Ranger review of the exported bundle.

## v1.20.2 — 2026-09-10 (agent-stats test alignment)

### Fixed

- **`make test` no longer fails on the mirror's CI.** v1.20.0 reworded the agent-stats CI-attempts health flag to "exceed implemented pipeline count" but left the older numeric-validation tests in `tests/agent-stats.bats` asserting the previous "exceed pipeline count" text. Local Bats 1.14.0 does not fail a test on a bare false `[[ ]]`, so the drift passed locally and only surfaced on CI. The assertions now match the current wording and carry `|| return 1` so they fail closed on every bats version.
- `scripts/templates/install-agent.sh` header no longer claims persistent memory for every registered agent; memory applies only where the agent declares it (Aristotle is stateless by design). Ranger review of the exported bundle.

## v1.20.1 — 2026-09-10 (README drift check)

### Fixed

- **`make gen` no longer fails on main** (PR #34). `scripts/docs-gen.sh` looked for `BEGIN SKILLS TABLE` / `BEGIN AGENTS TABLE` sentinels the README never carried and aborted, which also kept the boundaries, role-guard, and reviewer-block generators from running through `make gen`. Rendering the tables from frontmatter was tried and rejected (descriptions truncate mid-sentence; agent descriptions open with "Use this agent when…"), so the script is now a drift check: every skill directory has a row and every row names a directory, and the same for agents matched on the bold display name. A duplicated row, or two agent files that derive to the same display name, is reported rather than merged away. Exit 1 names each row to add or remove. New `check-readme` Makefile target, part of `make all` and an explicit step in the lint workflow. `tests/docs-gen.bats` (11 tests).
- README skills table gained the missing rows for `/handoff` and `/performance-review`.

## v1.20.0 — 2026-09-10 (advisory outcome, Aristotle framing check, mirror identity scrub)

### Added

- **Advisory terminal outcome for the swarm pipeline** (PR #33). A pipeline that correctly concludes the answer is not a code change (Aristotle's Phase 0 wrong-tool verdict, or a Move stating no code changes are needed) now lands in a third outcome, `advisory`, instead of being filed as blocked. `ticket-pickup` emits `pipeline_complete` with `outcome: advisory` (`tests_passed`/`first_pass` null, `files_changed` 0, `advisory_reason`), comments the verdict on the ticket, and returns the outcome to the swarm. `ticket-swarm` shows `[ADVISORY]`, comments it apart from blocked, adds an Advisory line to the summary and run log, adds `advisory` to `swarm_complete`, and defines `first_pass_rate` over `tickets_total − advisory`. `team-lead` and the `team-lead-waves` workflow carry an optional `advisory` array of `{ticket, verdict}` on the swarm-context return and never run failure analysis on it. `agent-stats.sh` counts advisory outcomes on their own line and excludes them from every first-pass denominator. `swarm-retro` no longer reads advisory as a misclassification. Schema: `outcome` and `advisory_reason` on `pipeline_complete`, nullable `tests_passed`/`first_pass`, optional `advisory` on `swarm_complete`. `tests/advisory-outcome.bats` pins the contract across all parties (14 tests).
- **Aristotle Phase 0 framing check** (PR #31). Before the five phases the agent asks whether the stated question is the right one and whether first principles is even the right tool; when analogy is, it answers in a short paragraph and stops instead of running a full deconstruction (a rate-limiting smoke test went from ~3400 to ~500 words with the same answer). Phase 1 interrogates the two to four load-bearing assumptions with Invert and Ladder-of-inference questions and gains a `Tooling` (Maslow's hammer) origin tag. Phase 5 requires a second-order-effects field naming at least one negative ripple. The Implementation Handoff rule states that measurement and instrumentation are code. The orchestrating skill names the Phase 0 stop as a legal outcome in both modes, with an override re-invocation line the memoryless agent conditions on; the shared role guard admits a Phase 0 framing verdict as a deliverable. `tests/agents-aristotle-content.bats` pins the wording (16 tests).
- **Mirror scrub rewrites company identities** (PR #32). `scripts/scrub-mirror-history.sh` passes a git mailmap to `filter-repo` when one exists at `${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles-guard/mirror-mailmap`, and the audit gains two identity passes: a mailmap pass counting author, committer, and tagger fields per source address, and an allowlist pass that flags any identity whose domain is not allowed (defaults plus one-per-line from `dotfiles-guard/mirror-allowed-domains`, or `SCRUB_ALLOWED_EMAIL_DOMAINS` as a full override). Addresses and domains are withheld from output unless `SCRUB_SHOW_UNLISTED=1`. `push` publishes only `SCRUB_PUSH_BRANCHES` (default `main`) plus tags and reports other remote branches without deleting them. Guards: CRLF mailmaps parse, a mailmap with no mapping lines is an error rather than a clean audit, `#` only comments at line start, globbing is disabled so a wildcard domain cannot match a file in cwd, an empty branch list is refused. CI installs `git-filter-repo` so the rewrite tests run. `tests/scrub-mirror-mailmap.bats` (21 tests).

### Fixed

- The autonomous Phase 0 stop no longer routes into a halt neither caller implemented; it is the advisory outcome above. The skill's truncation rule no longer treats a missing Implementation Handoff as the truncation signature (a Phase 0 stop legitimately has none; the sentinel is the test), and the boundary-validation clause covers the no-handoff case.
- The public mirror's history was rewritten with the mailmap: 436 company-address identity fields across main and 24 tags became 0, trees unchanged. Six historical pull-request refs on the mirror still reach pre-scrub commits and were left in place by decision.

### Notes

- The Aristotle changes were smoke-tested old-vs-new on three problems as Opus subagents (nine runs across three prompt revisions); recommendations were identical, rigor and length discipline changed. One run per cell, author-judged: a smoke test, not an eval.
- Every PR in this release went through a Ranger pass before merge, and each pass found something real that was fixed before merging: the agent/skill contract drift on #31, the mailmap-derived audit's blind spot on #32, and the team-lead-waves workflow's two-status enum on #33.

## v1.19.1 — 2026-09-10 (project-agnostic export)

### Fixed

- **Exported bundle is project-agnostic.** A Ranger review of the exported copies in the team skills repo found the maintainer's environment leaking into shipped text. Fixed at the source and in the generator: the Scout worked example named a specific repository where Ranger's twin line used `<project>`; Scout/Ranger/Optimus examples used the maintainer's Jira project keys (now `PROJ-####` / `ABC-123`); the Optimus agent's two overlay-skill bullets are now `CORE-ONLY` with generic `PORTABLE-ONLY` replacements, its skill-catalog rows for overlay skills are dropped on export, and its inline example list no longer names overlay skills. `check-portable-refs.sh` now forbids the company Jira keys outright, and the overlay skill namespace is no longer listed as an excused optional namespace in the portable notes, so any surviving overlay reference fails the checker.
- **`tests/export-skills.bats` assertions bind under bash 3.2.** Under macOS bash 3.2 a failing `[[ ]]` does not trip errexit and no operand of an `&&` list does, so every mid-test assertion was vacuous unless it was the test's final command (verified by mutation: mutated diagnostics left the suite green). Every mid-test assertion now ends in `|| return 1`. Three tests added (48 total).
- **`install-agent.sh` refuses a symlinked destination.** With dotfiles-core installed, `~/.claude/agents/<name>.md` is a symlink into the checkout; `cp` followed it and `--force` silently rewrote the git-tracked canonical agent file. The installer now refuses when the destination is a symlink, even with `--force`, and points at `--project`. Found by running the exported Ranger definition in fallback mode as a parity check.
- **Exported reviewer agents keep the DoD taxonomy without the file.** The `(if present)` qualifier on `~/.claude/DoD.md` read as conditional, so a fallback run dropped the nine-section tags; the exported sentence now says the sections apply either way.

## v1.19.0 — 2026-09-09 (portable export of the reasoning pipeline)

### Added

- **`scripts/export-skills.sh <target> [--check] [--owner-team …] [--owner-slack …]`** — renders self-contained copies of the nine reasoning-pipeline skills (`aristotle-deconstructor`, `optimus-planner`, `cyrus-tdd-engineer`, `forge`, `grill-me`, `to-prd`, `code-auditor`, `scout-reviewer`, `ranger-reviewer`) into a plain `skills/<name>/SKILL.md` repository for skills CLIs that cannot install `~/.claude/agents`, workflows, `_shared/`, or `evals/`. Agent definitions ship as `skills/<name>/agent.md` with a *Launching the agent* section (registered subagent → `general-purpose` fallback primed with `agent.md` → inline) and a `scripts/install-agent.sh` registration helper. Shared assets (turn-cap doc, handoff schemas, review heuristics, `code-auditor-score.js`) are duplicated per skill so single-skill installs work. SKILL.md frontmatter gains a `metadata:` block (`domain`, `status`, `bundle`, `tags`, `tools`, `mcp_servers`, optional owner fields). A README table is maintained between `REASONING PIPELINE TABLE` sentinels. `--check` exits 1 on drift.
- **`scripts/check-portable-refs.sh <skills-dir>`** — self-containment gate for an exported bundle: forbids core-only paths and export markers, requires every `/skill` reference to resolve to a bundle skill or be covered by the "optional external skills" paragraph, and verifies relative links resolve. Also guards against nested `SKILL.md` files (the CLI registers each one as a skill).
- **`scripts/templates/install-agent.sh`** — copied into every agent-backed exported skill; installs `agent.md` to `~/.claude/agents/<name>.md` (or `./.claude/agents/` with `--project`), refusing to overwrite a differing file without `--force`.
- **`.claude/_shared/portable/`** — `launch.md`, `bundle-notes.md`, `agent-notes.md` templates inserted into exported files.
- **Export markers** — `<!-- BEGIN CORE-ONLY -->` … `<!-- END CORE-ONLY -->` (dropped on export) and `<!-- PORTABLE-ONLY … -->` (unwrapped on export). Applied to the metrics-emit sections in `optimus-planner/SKILL.md` and `agents/cyrus-tdd-engineer.md`, the Cursor-hook paragraphs in `cyrus-tdd-engineer/SKILL.md`, the metric mentions in `_shared/agent-turn-cap-warning.md`, and the failure-handling lead-in in `code-auditor/SKILL.md`. Core rendering is unchanged (HTML comments).
- Makefile targets `export-skills` / `check-export` (`TARGET=…`, `EXPORT_ARGS=…`); `scripts/templates/*.sh` added to `LINT_FILES`.
- `tests/export-skills.bats` — 45 tests (21 in the initial cut, extended in the review follow-ups): CLI surface, render shape, metadata, idempotency and `--check` drift (including the missing-dir case), self-containment via `check-portable-refs.sh`, byte-identity of shipped assets, agent frontmatter preservation, inserted sections, README sentinel behaviour, and `install-agent.sh` semantics.
- README — "Publishing to a team skills repo" section.

### Notes

- The `metrics-emit` library skill is deliberately **not** exported: its only consumer (`/agent-stats`) is not part of the bundle, so emission instructions are stripped rather than guarded.

### Fixed (review follow-up)

- **`check-portable-refs.sh` no longer passes vacuously.** An empty resolved skill list is an error, not "clean (0 skills)"; a non-bundle `/skill` token is excused only when that exact token or its namespace wildcard (`/zz-*`, `/create-*`, …) literally appears in the file's optional-skills paragraph. Forbidden list gains the unqualified "Follow CLAUDE.md error handling defaults" phrase and `ob-[0-9]` obligation ids.
- **`export-skills.sh`:** an unterminated `CORE-ONLY` block aborts the render instead of truncating the file; `--check` also detects executable-bit drift on shipped scripts; the two-line "Follow CLAUDE.md error handling / defaults." wrap in the reviewer agents is rewritten robustly; `managed via dotfiles` is anchored so `dotfiles-core` survives; `EXPORT_SKILLS_CORE_DIR` lets tests render from a scratch copy.
- **Rendered bundle:** every `agent.md` is told to end completed runs with `<<task-complete>>` (the instruction previously lived only in the maintainer's global AGENTS.md); `review-heuristics.md` ships with every skill that cites it (cyrus, scout, ranger, code-auditor); `SKILL_DIR` resolution is spelled out; the fallback brief restates `disallowedTools` and the agent notes tell the agent to self-enforce them; per-skill *Requires* lists replace the all-nine sibling boilerplate; Optimus's memory step is qualified as registered-mode only; the shipped `auditor-composite.json` `$comment` cites `workflows/code-auditor-score.js`.
- **Canonical docs:** `agent-turn-cap-warning.md` and `cyrus-tdd-engineer/SKILL.md` now say Cyrus `maxTurns` is 300 (was 100); forge's private obligation id is `CORE-ONLY`.
- **`install-agent.sh`:** `name:` is sanitized (`^[A-Za-z0-9][A-Za-z0-9_-]*$`, whitespace/quotes stripped); `--project` resolves the git root instead of `$PWD`.
- Re-review follow-up: `Requires` lists name only skills a SKILL.md actually invokes (reviewers → `cyrus-tdd-engineer`; `grill-me` → `to-prd`; `forge` drops the transitive `cyrus-tdd-engineer`); the missing-sibling rule says earlier steps still run; the agent-notes memory bullet renders only for agents declaring `memory:`; launch text qualifies tool restrictions and memory as conditional.
- Tests assert diagnostic messages, not just exit codes, on every error path (`--check` drift kinds, usage errors, unterminated marker, clean-run positive control).
- Portability: no `sed -i` in `export-skills.sh` (BSD/GNU flag syntax differs; CI runs on Linux).
- `tests/export-skills.bats`: 45 tests, with a real-tree snapshot guard (`setup_file`/`teardown_file`) and coverage for every path above.

## v1.18.1 — 2026-09-09 (pipeline_complete emit contract: first_pass/classification)

### Fixed

- **Emitter drift produced a false 50% first-pass rate in `/agent-stats`.** `pipeline_complete` events from the Cyrus agent omitted `first_pass` and `classification`, and the aggregator counted a missing `first_pass` as a miss. Both sides fixed:
  - `.claude/agents/cyrus-tdd-engineer.md` — `first_pass` (derived `tests_passed && ci_fix_attempts == 0`) and `classification` (explicit `null` on direct invocations) are now required emit fields.
  - `.claude/skills/optimus-planner/SKILL.md` — direct-invocation emit includes `classification: null`.
  - `.claude/skills/ticket-pickup/SKILL.md` — `first_pass` wording aligned to the canonical rule, retry-awareness kept as the better-information case.
  - `.claude/skills/metrics-emit/SKILL.md` — documents both fields as required on `pipeline_complete`, with the derivation rule and the legacy-only consumer fallback.
  - `scripts/agent-stats.sh` — `def fp:` jq predicate derives `first_pass` for legacy events missing the field (explicit `first_pass: false` respected; explicit `null` treated as absent, documented at the decision site), applied to totals and both breakdowns.

### Added

- `scripts/agent-stats.sh` — health flag for contradictory emits (`first_pass: true` with `tests_passed: false`), fail-closed per the numeric-gate convention.
- `tests/agent-stats.bats` — four new tests: derivation from `tests_passed`/`ci_fix_attempts` (including the `By agent:` breakdown line), explicit-`false` no-override, and contradiction-flag positive/negative cases.

## v1.18.0 — 2026-09-02 (peer-toned, block-anchored reviewer comments)

### Changed

- **Reviewer comment defaults flipped** (Scout and Ranger). Behavior changes visible on every review:
  - **Tone: peer is now the default voice** — short, question-led, no restated context, no A/B prescription. Explanatory survives as the opt-in for authors with fewer than 10 contributions; ambiguous or unavailable author signal resolves to peer instead of deferring to the user. Minimal (bot authors) unchanged.
  - **Density budget** — a default comment body is at most two sentences, with prohibitions on restated context, A/B prescription menus, and positives padding. Blocking findings whose mechanism needs more room may exceed the ceiling (actionable beats terse).
  - **Anchoring: comments anchor to the affected block, not a single line** — the contiguous changed-line run plus its smallest enclosing syntactic construct, clamped to the `@@` hunk. Ranges crossing a hunk edge are truncated to the edge; single-line becomes the fallback shape. The four hard anchor constraints and the 422-fails-whole-review warning are kept verbatim.
- `.claude/agents/ranger-reviewer.md` / `.claude/agents/scout-reviewer.md` — posting sections updated to block-range anchoring with a pointer to the SKILL.md § ANCHOR-CONSTRAINTS contract; `.claude/skills/code-auditor/SKILL.md` descriptive prose updated to the new defaults (sentinel pointers unchanged).

### Added

- `.claude/_shared/reviewer-blocks/` — canonical home for the four reviewer contract blocks (`tone-calibration`, `anchor-constraints`, `findings-critique`, `verify-then-draft`) that were previously hand-synced byte-identical copies in both reviewer SKILL.md files. Spliced by the new `scripts/reviewer-blocks-gen.sh` (modeled on `role-guard-gen.sh`, multi-directive-per-file), enforced by drift tests per the existing generator convention — no hook call.
- `tests/reviewer-shared-blocks.bats` — fragment existence, generator idempotence/drift, cross-reviewer parity, fragment fidelity, directive presence.
- `tests/reviewer-tone-anchor-defaults.bats` — semantic guards for the peer default, density budget, affected-block anchoring, clamp rule, and the hard-constraint/422-warning regression guard.

## v1.17.0 — 2026-08-25 (multi-repo ticket decomposition)

### Added

- `.claude/skills/ticket-pickup/scripts/repo-registry.sh` — sole name→checkout oracle for the `## Repo registry` section in `~/.claude/overlay-context.md` (user-maintained overlay data; core never writes it). `list` and `resolve <name>` subcommands with resolution-time validation and distinct exit codes (not found / stale entry / no registry / malformed entry). Registry content is data, never executed. Covered by `tests/repo-registry.bats`.
- `multi_repo_split` metrics event — `.claude/evals/schemas/multi-repo-split-event.schema.json`, catalog entry in the metrics-emit skill, `event_type` enum addition in `metrics-event.schema.json`, and `tests/multi-repo-split-event.bats`. Emitted on both the decomposition-gate and notice paths so false positives are measurable. Consumed for real: `scripts/agent-stats.sh` gains a "Multi-Repo Splits" output section (gate/notice counts, notice-vs-gate false-positive ratio, gate-choice distribution; covered in `tests/agent-stats.bats`), and the swarm-retro quantitative step reads the same signal. `final_order` semantics (cancel/only/single emit the proposed order; differs only on reorder) and the gate-menu-to-enum mapping are pinned identically in the schema, the catalog, and the emit site.
- `tests/merge-order-format.bats` — parses the canonical Merge order example straight out of the pr-create-from-commits SKILL.md, keeping the documented sentinel block and entry-line grammar a tested contract.

### Changed

- `.claude/skills/ticket-pickup/SKILL.md` — three additions: Step 2.4 resolves a cold `repo:<name>` label to a checkout via the registry helper; Step 3 enrichment becomes registry-scoped, tagging each code reference with the repo it actually resolves in; Step 3.5 detects multi-repo scope from that resolution evidence, gates decomposition into per-repo Jira sub-tasks (notice-only when no registry exists), and hands confirmed splits to the unchanged swarm path.
- `.claude/skills/ticket-swarm/SKILL.md` — branch setup resolves `repo:<name>` labels to absolute checkout paths via the registry helper (blocked-ticket convention on any lookup failure); the three dispatch lists and the dry-run report gain a `Repo root:` line. When a resolved repo root differs from the cwd, branch creation uses plain `git -C` commands — the cwd-bound `newbranch` overlay alias is reserved for unlabeled tickets (same guard added to ticket-pickup Step 5.5).
- `.claude/skills/create-jira-ticket/SKILL.md` — new automation-only "Batch mode: repo-split sub-tasks": sequential creation with `repo:<name>` labels, pairwise `blocks` links added only after all creations succeed, Task+`Relates` fallback for projects without a Sub-task type, and clean-stop on any failure (never reports a partial batch as success). Tool list gains `createIssueLink`, `getIssueLinkTypes`, `getJiraProjectIssueTypesMetadata`.
- `.claude/skills/pr-create-from-commits/SKILL.md` — sentinel-delimited, machine-parseable "Merge order" PR-body section for repo-split sub-task PRs (informational only), plus a best-effort plain-language merge-order comment on the parent ticket after PR creation.
- `.claude/skills/overlay-init/SKILL.md` — the add-context route documents the canonical `## Repo registry` entry format as a known section.
- `scripts/consult-vocabulary.txt` — new `## Repo registry` entry.
- `README.md` — skill-table rows updated for create-jira-ticket, pr-create-from-commits, ticket-pickup, and ticket-swarm.

## v1.16.0 — 2026-08-13 (ADK workflow conversion + eval gates)

> Retroactive entry: this release was tagged at the PR #25 merge without a
> changelog entry; recorded 2026-08-25 when the gap was found during the
> v1.17.0 release.

### Added

- Typed handoff schemas for the agent pipeline (`aristotle-to-optimus.json`, `optimus-to-cyrus.json`, `auditor-composite.json`, `swarm-context.json`) with schema-contract tests, plus real-object validation in `tests/workflows`.
- Classifier answer key + conformance runner under `.claude/evals/`, with a ratcheting CI gate and eval-accuracy gating for swarm-retro memory promotion.
- Saved workflows: code-auditor scoring (`code-auditor-score`) and team-lead wave execution (`team-lead-waves`); staged-chain workflow conversion.

### Fixed

- Stats health gate fails closed on non-numeric input; metrics emit valid JSON on the bash 3.2 jq-absent path; install links workflow schemas and checks them in core-check; `parallel()` documented as taking thunk arrays; `<<task-complete>>` sentinel scoped to prose-orchestrated calls.

## v1.15.2 — 2026-07-29 (shape CI + mirror history scrub)

### Added

- `scripts/check-leakage-shapes.sh` — secret-free structural leakage scan for public CI and fork PRs: flags in-tree `leakage-tokens.txt`, `dotfiles-guard/` material, and corporate email shapes in `.claude/` publication surfaces without embedding company-specific token values.
- `tests/leakage-shapes.bats` — coverage for the shape scan.
- `make check-leakage-shapes` — Makefile target wired into `.github/workflows/lint.yml` as an always-on CI step.

### Changed

- `scripts/scrub-mirror-history.sh` — gains a `push` subcommand for force-pushing scrubbed bare mirrors; audit output lists release tags to re-apply.
- `PROTOCOL.md` — documents the shape scan as the fork-PR coverage layer alongside the structurally skipped company-token scan.

### Ops

- Public mirror history rewritten to remove `scripts/leakage-tokens.txt` from all commits (`git filter-repo` + force-push). Fork owners may need to rebase.

## v1.15.1 — 2026-07-29 (publication-gate follow-ups)

### Added

- `scripts/scrub-mirror-history.sh` — audit/scrub helper for removing `scripts/leakage-tokens.txt` from the public mirror's git history (`audit` and `scrub` subcommands; scrub requires `git-filter-repo` and a manual force-push).

### Changed

- `scripts/lib-core-symlinks.sh` — `_install_git_hook` resolves the real gitdir via `git rev-parse --git-dir`, so pre-commit and pre-push hooks install in submodule worktrees (`.git` is a file) as well as standalone clones.
- `tests/test_helper.bash` — pins synthetic `LEAKAGE_*` guard fixtures in every test so migration/content leakage checks run on CI instead of silently skipping.
- `tests/install-precommit-hook.bats` — fixtures use real git repos; submodule gitdir install is tested explicitly.

### Fixed

- `scripts/role-guard-gen.sh` — empty `_tmpfiles` array no longer triggers an unbound-variable error on exit when no fragments were written.

## v1.15.0 — 2026-07-29 (externalized leakage gate)

### Added

- `scripts/pre-push.sh` — a publication-set leakage gate, installed as the `pre-push` git hook by `install.sh` via `_install_git_hook`. Where the pre-commit check scans only the working tree (early warning), the pre-push gate scans every outgoing commit in the pushed range — each commit's **full tree** plus its **metadata** (author/committer identity and commit message) — so a token buried in an intermediate commit, or in a commit message, can never reach a remote even if a later commit removed it from the tree.
- External token-data contract — the token list no longer lives in this repo. It is materialized outside every working tree at `${XDG_CONFIG_HOME:-~/.config}/dotfiles-guard/leakage-tokens.txt` by an overlay installer, alongside a `company-context` marker file. Semantics are fail-closed: marker present but list missing (or empty) is a hard configuration error, never a silent pass; marker absent means the machine carries no company context and the checks skip cleanly.
- `tests/pre-push-hook.bats` — coverage for the publication-set gate, exercising the mechanism entirely on synthetic tokens.
- `.github/workflows/lint.yml` — the company-token scan is now a **structurally skipped** step on runners without the guard data: a visible "skipped" status in the run, never a silent green. Lint, the consult-grammar check, and the synthetic-token test suite still run everywhere.

### Changed

- `scripts/check-no-leakage.sh` — reads the external token list instead of an in-tree file; output is content-free (file/line references only — matched content is withheld by design, because the checker's own output is a publication channel); gains a `--commits` mode that reads commit SHAs from stdin and scans each commit's tree and metadata (used by the pre-push gate); fails closed with a distinct exit code when the company-context marker exists but the list is missing or has no effective tokens.
- `tests/leakage-check.bats` — rewritten on synthetic tokens pointed at fixture list/marker files, so the detection mechanism is fully testable in public CI without the real token data.

### Removed

- The in-tree token list (`scripts/leakage-tokens.txt`) and the per-file scan exclusions it required — the list's own presence in the tree was the leak the check existed to prevent.

## v1.14.2 — 2026-07-16

### Added

- `.claude/agents/optimus-planner.md` — reuse-vs-duplication planning discipline. A new **Pre-Plan Investigation Step D (Reuse audit)** greps the codebase for an existing helper/util/service that covers each capability *before* planning to write a new one, and a new plan-template **Section 4a (Reuse & Consolidation)** carries the findings forward: existing code to call, extend-don't-fork targets, justified new shared code (with a mandated shared location), and pre-existing duplication to flag as follow-up. 4a is in the always-include set and stays even in short-form plans (a one-file change is where a stray duplicate slips in). Optimus can flag a too-narrow helper for Cyrus to **generalize or modularize**, with **KISS as the explicit ceiling** — the minimal change that closes the actual gap, never a framework for hypothetical callers.
- `.claude/agents/cyrus-tdd-engineer.md` — a new **"Search Before You Build — Reuse Over Duplication"** rule (check plan §4a → grep the repo → reuse / extend / justified-write-new) with a one-sentence justification requirement mirroring the existing mocking-justification pattern, a **KISS-capped** extend/generalize branch, a **Self-Verification checklist** line, and a **parallel-mode note** covering the gap where two same-wave Cyrus agents can't see each other's in-flight helpers (new shared code goes to §4a's designated location; suspected collisions surface for between-wave dedup). Root cause addressed: each agent sees only its own task, so nobody was responsible for asking "does this already exist?" — the fix lives in Optimus (plan for reuse) and Cyrus (check before building), mirroring the existing `frontend-design` annotate-then-act pattern. Aristotle intentionally untouched (strategic role, never names file paths).

### Changed

- `.claude/agents/optimus-planner.md`, `.claude/skills/optimus-planner/SKILL.md` — Plan Critique check #4 renamed **"Boundary fit & reuse"** (folded reuse into the existing check rather than adding a sixth, keeping the "five staff-grade checks" count in sync across the agent file and the skill's verbatim critique block); an unjustified new utility is now an explicit ❌. An unjustified new helper is scored as the duplicate it will become at implementation time.

## v1.14.1 — 2026-07-15

### Added

- `_shared/agents-md/20-task-orchestration.md` § "Code Comments" — a new rule forbidding **agent-pipeline vocabulary** from leaking into shipped product source. Comments, code identifiers, log strings, and JSX in shipped files must not reference the internal planning pipeline: agent names (Aristotle/Optimus/Cyrus/Scout/Ranger), plan step numbers (`Step 3`, `Step 4a`), assumption/risk IDs (`A9`, `A10`, `risk R6`), or wave/handoff/gate framing. A bare ticket key (`// PROJ-1234:`) stays fine. These tokens are build-time scaffolding, not facts about the code, and mean nothing to a future reader who never saw the plan — the same class of problem as narrative comments, one step more opaque. Regenerated into `.claude/AGENTS.md.generated` in lockstep. (#20)
- `.claude/agents/cyrus-tdd-engineer.md`, `.claude/agents/optimus-planner.md` — role-tuned copies of the rule placed where leaks originate: Cyrus strips/rewrites leaked tokens from Optimus snippets before committing (snippets are copied into real files verbatim), and Optimus keeps `Step N` / risk-ID / agent-name framing in plan prose and structure, never inside a code block. (#20)
- `.claude/agents/scout-reviewer.md`, `.claude/agents/ranger-reviewer.md` — a new review flag alongside "Narrative comments" so both reviewers catch the leak at PR time, with the same severity model (Suggestion by default, escalate to Important if pervasive). `code-auditor` intentionally left untouched — it's a pure router that produces no findings and inherits the rule by delegating to Scout/Ranger. (#20)

### Fixed

- `.claude/skills/babysit-prs/scripts/babysit-state.sh` — `_mtime` now uses a platform-correct `stat` directive so the babysit state store reads modification times correctly across BSD/macOS and GNU/Linux `stat` flavors, rather than silently failing on one. (#19)

## v1.14.0 — 2026-07-06 (babysit-prs)

### Added

- `/babysit-prs` skill (`.claude/skills/babysit-prs/`) — a `/loop`-driven orchestrator that watches open PRs and, behind escalating typed opt-in flags (`--review-only` default, `--fix`, `--approve`, `--merge`), reviews / fixes / approves / merges them behind a reversibility × blast-radius gate. One tick per invocation; `/loop` owns cadence. No companion agent: it composes `/code-auditor` → Scout/Ranger for review and Cyrus for fixes, owning only the scheduling, gating, and I/O glue. Internally split into a read-only **Watcher** (target resolution, one `gh pr view` per PR, transition/CI classification) and an in-session **Actor** (the only half that mutates); every accept/hold/settle/stop decision is a call to the tested `babysit-gate.sh`, never re-derived in prose. Safety posture: merging a teammate's PR you did not name is structurally impossible (foreign authorship is high blast-radius; merge requires blast-radius `!= high`), and every safety-relevant comparison fails **closed** on absent/non-numeric input.
- `.claude/skills/babysit-prs/scripts/babysit-gate.sh` — the pure-function decision core (`decide`, `merge-gate`, `blast-radius`, `flake-tick`, `fingerprint`, `converged?`, `settle?`, `rearm?`, `auto-approve?`, `defer?`, `stop?`): JSON/args in → token on stdout, exit 0, no side effects.
- `.claude/skills/babysit-prs/scripts/babysit-state.sh` — per-run JSON state store; atomic write-temp-then-rename that refuses to commit empty content; single-writer per tick.
- `.claude/skills/babysit-prs/data/state-schema.json` — documents and round-trip-fixtures the per-run state shape.
- `tests/babysit-{gate,state,routing}.bats` — 124 tests, auto-discovered by `make test`. Adversarial coverage includes the fail-open regression (non-numeric/absent safety input → HOLD/high-blast, never ALLOW), line-independent fingerprints, per-name flake keying, a state-corruption regression (a malformed `--set` key leaves the state file byte-identical), and the octal-leading-zero fail-open (a stringified `"0450"` size must gate as `high:size`, not slip through as `low`).

### Changed

- `Makefile` — `make lint` now shellchecks skill-local scripts (`.claude/skills/*/scripts/*.sh`) in addition to repo-root `scripts/*.sh`; the nested glob no-ops cleanly when a skill ships none. Skill scripts back consequential actions, so they are gated by CI rather than a manual reminder.
- `_shared/claude-md/10-agent-routing.md`, `_shared/claude-md/20-trigger-skills.md` — name-prefix (`Babysit, ...`) and trigger-phrase routing rows for the new skill, regenerated into `.claude/CLAUDE.md.generated` in lockstep.

### Fixed

- `.claude/skills/babysit-prs/scripts/babysit-gate.sh` — forced base-10 in the two `$(( ))` arithmetic sites (`_blast_radius` churn, `flake-tick` counter). A digit-only but leading-zero size string (e.g. `"0450"`) previously read as **octal** (296 decimal, under the 400 threshold when the true value 450 is over it), silently failing the size veto **open** to `low` — or crashing on an invalid octal literal like `"0800"`. Both violated the gate's fail-closed contract. Found by Ranger on the pre-merge pass and verified by execution before and after the fix.

## v1.13.0 — 2026-06-22 (revert Fable pins to opus alias)

### Changed

- `.claude/agents/aristotle-deconstructor.md`, `.claude/agents/optimus-planner.md` — reverted `model: claude-fable-5` (pinned in v1.11.0) back to the `opus` alias. A pinned raw model ID has **no auto-fallback**: if `claude-fable-5` is disabled or withdrawn, the pinned agents do not fall back to `opus`/Opus 4.8 — the spawn errors or falls through to the session model, never to the intended tier. An alias can never be stranded that way (it always resolves to whatever the platform currently ships for the tier), and it keeps auto-upgrade. Net: both deepest-reasoning agents are back on the strongest auto-upgrading tier with no stranding risk.
- `.claude/_shared/model-tiers.md` — table moves Aristotle/Optimus back to `opus`; dropped the pin-tradeoff note; rewrote the "Non-aliased tiers" Fable entry to explain *why no agent pins it* (the no-auto-fallback + auto-upgrade-loss reasoning) and to recommend a session `/model` override over a permanent pin when Fable's tuning is genuinely wanted; refreshed the alias-resolution date stamp. Doctor Step 6c logic is unchanged — it remains pin-aware and forward-safe, it just finds zero pinned agents now.
- `.claude/skills/doctor/SKILL.md` — Step 6c prose reworded so the pin mechanism is described conditionally ("if any agent is pinned…") rather than asserting present-tense that pinned agents exist, since the revert leaves zero. The validation logic is unchanged.

## v1.12.0 — 2026-06-10 (comment marker + token economy)

### Added

- `_shared/agents-md/20-task-orchestration.md` § "Token Economy" — a new Core-Principles-adjacent section making the kit's implicit cost discipline explicit so every skill/agent inherits it: scope before exploring (a one-line constraint rules out wide token-burning investigation; this is also *why* Optimus plans before Cyrus builds), batch/parallelize independent agent calls rather than serializing follow-ups (each subagent call re-sends its prompt + re-reads context — `code-auditor`'s 3-agent fan-out is the model), prefer targeted edits over regenerating unchanged output, route work to the cheapest sufficient model tier (links `model-tiers.md`), and weigh subagent offload against its per-call re-send cost. Distilled from the transferable ~3 of 23 tactics in a Claude-usage-reduction article (the rest were claude.ai consumer-product advice already covered by `/handoff`, `/smart-compact`, `/smart-statusline`, `/schedule`, and the skills-load-on-demand architecture).

- `_shared/agents-md/20-task-orchestration.md` § "Automated Comment Marker — 🤖 prefix" — a canonical global rule: every comment an agent posts on the user's behalf (Jira issue comments, GitHub PR review/inline/general comments, GitHub issue comments) is prefixed with `🤖 `, even when the user approved the exact text — approval makes the content theirs, authorship is still the agent. One carve-out: omit only on explicit user instruction ("post as me, no robot prefix"). Explicitly scoped to *comments* — commit messages, PR titles, PR bodies, and Slack posts follow their own separate conventions. Replaces the previous state where the 🤖 marker was sprinkled only into the example comment strings of `ticket-pickup`/`ticket-swarm` (Jira-only, unenforced).
- `tests/automated-comment-marker.bats` (13 cases) — guards the canonical rule's presence in the fragment + generated AGENTS.md, its Jira/GitHub coverage and "unless instructed" carve-out, that all six posting surfaces (ticket-pickup, ticket-swarm, scout/ranger skills, scout/ranger agents) reference it, and that the autonomous Jira pings still carry the inline prefix. Per Ranger's self-review of this change: the four reviewer-surface assertions check the operative `🤖 ` prefix *instruction* (not just the section-name citation) so a regression that kept the heading but dropped the rule fails the suite — verified via a mutation test; the generated-file check asserts a body line as well as the heading; and the in-section emoji grep is scoped so it can't pass on an unrelated future occurrence.

### Changed

- `.claude/skills/scout-reviewer/SKILL.md`, `.claude/skills/ranger-reviewer/SKILL.md`, `.claude/agents/scout-reviewer.md`, `.claude/agents/ranger-reviewer.md` — the comment-posting steps and gate rules now require the `🤖 ` prefix on every posted PR comment and approval message (visible in the draft the user approves), citing the canonical AGENTS.md rule. Previously these GitHub paths had no marker at all.
- `.claude/skills/ticket-pickup/SKILL.md`, `.claude/skills/ticket-swarm/SKILL.md` — the inline 🤖 voice note now points at the canonical AGENTS.md rule as the source of the requirement, rather than implying it's a skill-local convention.
- `_shared/agents-md/20-task-orchestration.md` — clarified (per Ranger's review) that `/code-auditor` routes to Scout/Ranger but never posts to GitHub itself, so the prefix is applied by the delegated reviewer, not the auditor — resolving a contradiction with code-auditor's own "never post to GitHub" role guard.

## v1.11.0 — 2026-06-10 (review heuristics)

### Added

- `.claude/skills/code-auditor/references/review-heuristics.md` — canonical, narrowly-scoped reference for a few test/review heuristics shared by Scout, Ranger, and Cyrus: the four lies of a green diff (test asserts a mock was called not the result; dead code wired in nowhere; placeholder behind a type contract; type/contract error the happy-mock hides), the "test only code you own" filter, scope-feedback-to-the-diff, mechanical-invariant enforcement, and re-evaluating harness complexity on model upgrades. Distilled from Anthropic/OpenAI/Huntley harness research (via the `crodrigues3/harness` evaluator) and re-expressed for this kit's stack and idiom; provenance noted in the doc header.

### Changed

- `.claude/agents/ranger-reviewer.md`, `.claude/agents/scout-reviewer.md` — the Testing checklist now carries a one-line-per-archetype summary of the four lies of a green diff, framed as **correctness** findings (so they survive confidence filtering rather than being dropped as coverage nits), each pointing at the canonical reference.
- `.claude/agents/cyrus-tdd-engineer.md` — new "Test Only Code You Own" section after the Mocking Decision, reconciled with the 80% coverage threshold (wrapper pass-through lines don't earn their keep), cross-linked to the mocking tree, self-verification checklist, and the canonical reference.
- `.claude/skills/code-auditor/SKILL.md` — routing-handoff section now points reviewers at the shared `review-heuristics.md` (the auditor routes, it does not apply them).
- `.claude/agents/aristotle-deconstructor.md`, `.claude/agents/optimus-planner.md` — pinned `model: claude-fable-5` (was the `opus` alias). Fable 5 is positioned for "the hardest and longest-running tasks," which fits the two deepest-reasoning, least-latency-sensitive agents: first-principles deconstruction (Aristotle) and execution planning (Optimus), where plan quality gates everything downstream. These are explicit pins, not aliases, because Fable is not an `opus`/`sonnet` alias target — the accepted tradeoff is that these two no longer auto-upgrade and must be re-pointed manually on future model releases. Ranger, Cyrus, and Scout stay on their `opus`/`sonnet` aliases.
- `.claude/_shared/model-tiers.md` — refreshed the stale "Expected alias resolution" block (was dated 2026-04-20, `opus → claude-opus-4-7`) to 2026-06-10 reality verified against the `/model` picker: `opus → claude-opus-4-8`, `sonnet → claude-sonnet-4-6`, `haiku → claude-haiku-4-5`. Moved Aristotle and Optimus to a pinned `claude-fable-5` tier in the assignment table with rationale + an explicit pin-tradeoff note (auto-upgrade lost, revisit each release), and documented Fable 5 under "Non-aliased tiers" as a selectable tier reached only by pin or session override. No Mythos tier exists in the picker; none was added.
- `.claude/skills/doctor/SKILL.md` — Step 6c no longer hardcodes a model version (it pointed at `claude-opus-4-7`) and now understands pinned-ID tiers: it validates aliased agents against the alias and pinned agents against the exact ID the doc marks `(pinned)`, treating a matching pin as intentional rather than drift.

## v1.10.0 — 2026-06-09 (performance-review)

### Added

- `/performance-review` skill (`.claude/skills/performance-review/SKILL.md`) — a company-agnostic engine that drafts an honest, evidence-backed performance self-review into a Google Doc with every Jira ticket / PR / repo hyperlinked. Two modes (year-end retrospective verdict; mid-year forward-looking checkpoint) and calibrates the rating recommendation to the user's role/level and stated audience. Reads company specifics (fiscal calendar, Jira cloudId, GitHub host, template doc, rating ladder) from `~/.claude/performance-review.yaml`, with built-in defaults if absent — same core/overlay split as `policies.yaml` for `/briefing`.
- `references/honesty-bar.md` — the eight rules (verify every ticket, shipped-vs-built language, honest metrics, audience-altitude jargon stripping, initiative-vs-ownership, level-calibrated self-rating, promotion angle, section consistency) plus the pre-submit audit checklist that make a self-review survive calibration scrutiny.
- `references/evidence-engine.md`, `references/google-docs-linking.md`, `references/config-defaults.md` — the exact Jira/GitHub gathering commands, the Docs-API run-coalescing / link-bleed gotchas, and the YAML schema with graceful fallbacks.

### Fixed

- `scripts/check-no-leakage.sh`, `scripts/check-consult-grammar.sh` — replaced `mapfile` (a bash 4+ builtin) with portable `while-read` loops. `mapfile` crashed under the repo's target macOS stock bash 3.2, which blocked every commit since both hooks run from `scripts/pre-commit.sh`.

## v1.9.0 — 2026-06-09 (overlay tooling)

### Added

- `/overlay-init` skill (`.claude/skills/overlay-init/SKILL.md`) — scaffolds a new dotfiles-core overlay and configures existing ones. Routes a bare invocation to scaffolding and `add-skill` / `add-fragment` / `add-context` to the configure sub-generators. The `add-context` route writes the overlay half of the bilateral consult-instruction contract and machine-checks the precise core-side gap (the `consult-vocabulary.txt` entry plus a core SKILL.md consult-line), routing the core-side change to `/core-edit` without auto-editing core.
- `scripts/new-overlay.sh` — deterministic scaffold engine: `new-overlay.sh <target-dir> [overlay-name] [--force] [--core-url <url>]`. No-clobber guard, `origin`-derived submodule URL with a local-path guard (errors to `--core-url`), metacharacter-safe `awk` token substitution (`{{OVERLAY_NAME}}` + `{{CORE_URL}}`), `--force` idempotency, `git init` + `git submodule add` + stage (no auto-commit), and a non-destructive final `bash install.sh --check`.
- `scripts/overlay-skeleton/` — the constant overlay skeleton committed once as gate-covered `.template` fixtures (with a `dotclaude/` rename) so they stay invisible to the consult-grammar and leakage scanners by construction; the engine copies them rather than generating the orchestrator per-overlay.
- `tests/new-overlay.bats` (9-case matrix, offline local bare-repo submodule fixture) and `tests/overlay-skeleton.bats` (fixture well-formedness + a self-verifying gate-safety guard).

### Changed

- `scripts/lib-overlays.sh` — `apply_manifest` now treats an **absent** manifest as an optional no-op (`return 0`), mirroring `concat_fragments`' optional-overlay-dir contract. A present-but-malformed manifest, or a declared fragment whose source is missing, still errors.
- `README.md` — "How to create your own overlay" rewritten: `/overlay-init` is now the primary path; the hand-authored heredoc `install.sh` step is removed and the manual fallback points at the shipped `scripts/overlay-skeleton/install.sh.template` fixture (single source of truth).
- `_shared/claude-md/20-trigger-skills.md` — added the `/overlay-init` trigger-routing row (regenerates `CLAUDE.md.generated`).

### Fixed

- `.gitignore` — ignore `.claude/scheduled_tasks.lock`, a Claude Code runtime artifact that should never be committed.

## Unreleased — v1.4.0 (Cohort 1: protocol-invisible hygiene)

### Added

- `PROTOCOL.md` — single source of truth for the consult-instruction grammar, bilateral overlay contract, enforcement evolution path (Cohort 1 PROVISIONAL → Cohort 2 positive grammar), and design rationale. Includes 16 shape-lint assertions in `tests/protocol-artifact.bats`.
- `scripts/_lib.sh` — new `_iter_core_skill_dirs` helper that replaces the duplicated doubled-slash glob in both `lib-core-symlinks.sh` and `core-check.sh`. Six assertions in `tests/skills-iteration.bats`.
- `.github/workflows/lint.yml` — GitHub Actions CI for the public mirror: runs `make all` (lint + check-leakage + bats tests) on every PR and push to `main`/`master`.
- `scripts/lib-core-symlinks.sh` — `_install_precommit_hook` function; auto-installs `scripts/pre-commit.sh` → `.git/hooks/pre-commit` during `install.sh`. Idempotent; skips submodule worktrees where `.git` is a file, not a directory; backs up existing regular-file hooks (husky, lefthook, hand-written) before symlinking. Six assertions in `tests/install-precommit-hook.bats`.

### Changed

- `scripts/lib-core-symlinks.sh`, `scripts/core-check.sh` — skill-dir iteration now delegates to `_iter_core_skill_dirs` (no behavior change; cosmetic path normalization).

### Fixed

- Doubled-slash glob `"$core_dir/.claude/skills/"/*/ ` in `lib-core-symlinks.sh:94` and `core-check.sh:36` — trailing slash inside the quoted segment produced `…/skills//*/ ` on some shells. Now produced by the helper via proper concatenation.

### Removed

- `scripts/lib-symlinks.sh`, `scripts/lib-seeds.sh`, `scripts/check.sh` — zero-consumer dead code (un-prefixed overlay forks never wired into `install.sh`; `check.sh` superseded by `core-check.sh`). Deleting `check.sh` silences 14 pre-existing SC2088 shellcheck warnings.

## v1.3.0 — 2026-05-14

- `/self-evaluate` skill: runtime mode detection picks core or overlay rubric automatically. Standalone-core sessions can self-audit during bootstrap; overlay sessions retain `--core` flag.
- `/handoff` skill: cross-session reasoning trails — capture typed rejections and next intent for the next session.
- Rubric: §8 Hostile-Read Anchors + §9 Contract Enforcement Audit. Verifiers check the artifact against itself; TIGHT/LEAKY/DECORATIVE contract status with axis-cap-at-4 rule for LEAKY/DECORATIVE.
- README: skills table updated with `/self-evaluate` row.
- Bug fixes: backup collision-safe suffix counter; seed backup before `--reseed` overwrite; core-check resolves symlink target before freshness check.
