# dotfiles-core

Universal Claude Code agent pipeline framework.

## What it is

`dotfiles-core` is a public, opinionated framework for Claude Code. It ships 30+ workflow skills, 5 reasoning agents (Aristotle / Optimus / Cyrus / Ranger / Scout), shared role-guards and responsibility-boundary docs, tested installer, and full-history leakage checking — everything needed to run a production-grade AI-assisted engineering workflow from a standalone install or as the foundation of a company/personal overlay.

## Prerequisites

- **Claude Code CLI** (`claude` command on `$PATH`). Install: `curl -fsSL https://claude.ai/install.sh | bash`, or visit [claude.ai/install](https://claude.ai/install). The installer can do this for you if `claude` isn't found.
- **bash 3.2+** (macOS default; Linux default).
- **git 2.x+** with submodule support.
- **macOS or Linux**. Windows isn't tested; WSL likely works but is unverified.
- Optional, only for some skills/tooling: `bats` (running tests), `shellcheck` (linting), `gh` (used by `/pr-create-from-commits` and similar).

## Quickstart

There are two equally-supported install paths. Pick whichever matches your use case.

> **A note on URLs.** This repo is mirrored to multiple Git hosts. Replace `<repo-url>` in the commands below with the URL of whichever mirror you have access to — for example, an internal Git host inside your company, or a public GitHub mirror. The installer behaves identically regardless of source.

### Option 1 — Standalone install

Use this when you want to run `dotfiles-core` directly without building your own overlay. Good for evaluating, learning the framework, or using it as-is.

```bash
git clone <repo-url> ~/dotfiles-core
cd ~/dotfiles-core && bash install.sh
```

### Option 2 — Overlay install

Use this when you want to layer your own customizations (aliases, personal skills, machine-specific MCP config, secrets handling) on top of `dotfiles-core`. The overlay owns *your* customizations; `dotfiles-core` is consumed via git submodule and updates independently. See [How to create your own overlay](#how-to-create-your-own-overlay) below for the one-time setup.

```bash
git clone --recurse-submodules https://github.com/<you>/<your-overlay>.git ~/dotfiles
cd ~/dotfiles && bash install.sh
```

The `--recurse-submodules` flag is **required** for overlay installs — without it, the `dotfiles-core` submodule is empty and the installer halts with a clear error. If you forgot:

```bash
cd ~/dotfiles
git submodule update --init --recursive
bash install.sh
```

## What the installer does

Both install paths create symlinks under `~/.claude/`:

- `~/.claude/skills/<each-skill>/` → skills inside the cloned repo (or, for overlay installs, into the submodule for universal skills and into the overlay for overlay-specific ones).
- `~/.claude/agents/<each-agent>.md` → reasoning agent files.
- `~/.claude/_shared/` and `~/.claude/evals/` → real directories holding per-entry symlinks to core's shared docs, role-guards, eval schemas and scripts. Overlay-owned children (`claude-md.d/`, `agents-md.d/`, `overlay-context.md`, leakage tokens) live beside them untouched. See [PROTOCOL.md § Path ownership](PROTOCOL.md#path-ownership-under-claude).
- `~/.claude/CLAUDE.md` and `~/.claude/AGENTS.md` → rendered from numbered fragments at install time.

The installer also installs two universal Claude Code plugins from the official Anthropic marketplace, declared in `plugins.txt` at the repo root:

- `frontend-design@claude-plugins-official` — production-grade frontend interface guidance
- `playwright@claude-plugins-official` — browser automation and testing

Plugin install is idempotent and gracefully skips if the `claude` CLI is unavailable. Overlays may layer additional plugins via their own `.claude/plugins.txt`; the two lists are union-installed.

On macOS it also installs the Homebrew formulae core skills need, declared in `brew.txt` (today `ffmpeg`, for `/record-demo`). Formulae already installed are skipped. Without `brew` it prints the formulae to install yourself, a failed install only warns, and `install.sh --skip-brew` (or `DOTFILES_SKIP_BREW=1`) skips the step.

The installer is **idempotent** — re-run it any time. It leaves symlinks that already point into core alone, replaces a real file or directory whose content is byte-identical to core's silently, moves any other collision to `~/.claude/.backups/<timestamp>/<path>` before linking (it never prompts), and reports what changed.

## Verify the install

```bash
bash install.sh --check     # reports symlink health without modifying anything
```

Then restart Claude Code, run `claude`, and try a slash command:

```
/forge
```

If `/forge` (and other commands like `/briefing`, `/doctor`, `/code-auditor`) appear in the slash-command menu, the install succeeded.

## First steps

Once installed, try one of these to see the framework in action:

- **`/forge`** — five-stage pipeline from rough idea to built and tested code.
- **`/grill-me <plan>`** — relentless interview to stress-test a design.
- **`/code-auditor`** — complexity-aware code review on your current branch.
- **`/doctor`** — full health check of the install.
- **`/briefing`** — session-start situation report (works best with Jira/GitHub configured).

## Troubleshooting

- **`install.sh` says "dotfiles-core installer not found"** (overlay path) → run `git submodule update --init --recursive` from the overlay root, then re-run `bash install.sh`.
- **Slash commands don't appear** → restart Claude Code. The CLI loads skills at session start, not while a session is running.
- **`make test` fails with `DOTFILES_DIR not set`** → use `make test`, not raw `bats`. The Makefile injects `DOTFILES_DIR` for the test environment.
- **Pre-commit or pre-push hook rejects a change citing leakage** → the check is intentional and withholds matched content by design. Compare the referenced file/line against the token list at `${XDG_CONFIG_HOME:-~/.config}/dotfiles-guard/leakage-tokens.txt` and rename the offending reference. If the hook reports the token list missing while the company-context marker exists, re-run your overlay's `install.sh`.
- **Symlink collision warning** → in the local layout `install.sh` moves a real file or directory that differs from core's to `~/.claude/.backups/<timestamp>/<path-relative-to-HOME>` before linking — never to a `.bak` sibling, which Claude Code would load as a skill. Inspect and delete the set once you're sure. Sets older than `DOTFILES_BACKUP_RETENTION_DAYS` (default 30) are pruned on the next install; set it to `0`, `never` or `off` to keep them, and `DOTFILES_BACKUP_ROOT` to move the store. In the yadm layout the entry is overlay-owned and is kept with a note instead.

## Uninstall

```bash
bash install.sh --check     # list what was installed
# Remove the symlinks under ~/.claude/ that point into your clone (this also
# covers ~/.claude/CLAUDE.md and ~/.claude/AGENTS.md when core rendered them):
find ~/.claude -maxdepth 3 -type l -lname "*dotfiles-core*" -delete
# Do not `rm -rf ~/.claude/{_shared,evals,skills,agents}`: since v1.21.0
# _shared and evals are real directories that may also hold overlay-tracked or
# hand-written files, and skills/ and agents/ may hold overlay-only entries.
# Finally, drop the clone itself:
rm -rf ~/dotfiles-core   # or your overlay directory
```

## Architecture — three-repo model

```
┌─────────────────────────────────────────────┐
│  dotfiles-core (this repo — public, MIT)    │
│  30+ universal skills, 5 reasoning agents   │
│  _shared/, scripts/, tests/, install.sh     │
└──────────────────┬──────────────────────────┘
                   │ git submodule
        ┌──────────┴──────────┐
        │                     │
┌───────▼──────┐     ┌────────▼────────┐
│  company     │     │  personal       │
│  overlay     │     │  overlay        │
│              │     │                 │
│  company-    │     │  personal       │
│  specific    │     │  aliases,       │
│  skills,     │     │  skills, etc.   │
│  aliases,    │     │                 │
│  MCP config  │     │                 │
└──────────────┘     └─────────────────┘
```

Universal improvements land in core. Overlays adopt them via explicit submodule pointer-bump commits. Company secrets and private tooling never touch core.

## How to create your own overlay

An overlay is your personal or company-specific repo that consumes `dotfiles-core` as a git submodule and adds whatever else you need.

### One-time setup — primary path (recommended)

Run `/overlay-init` in Claude Code, or invoke the engine directly:

```bash
bash ~/.claude/dotfiles-core/scripts/new-overlay.sh ~/dotfiles [overlay-name] [--core-url <url>]
```

The engine creates the full skeleton (including `install.sh`, `.claude/overlay-fragments.yaml`, `.claude/overlay-context.md`, `.gitignore`, `README.md`, and `scripts/install-overlay.sh`), wires `dotfiles-core` as a git submodule at `.claude/dotfiles-core/`, runs `git init`, stages everything (no commit), and runs `bash install.sh --check` as a smoke test.

Flags:
- `overlay-name` (optional second positional arg) — defaults to the basename of the target directory.
- `--force` — allow scaffolding into a non-empty target (overwrites existing skeleton files).
- `--core-url <url>` — override the submodule URL. **Required** when the `dotfiles-core` origin is a local path (the engine refuses to bake a local path into `.gitmodules`).

After the engine finishes, review the staged skeleton, then commit and push:

```bash
cd ~/dotfiles
git remote add origin https://github.com/<you>/<your-overlay>.git
git commit -m "Initial overlay setup"
git push -u origin main
bash install.sh
```

### One-time setup — manual fallback

If you prefer to wire things by hand:

1. **Create a new repo** on your GitHub (private or public — your call). Clone it locally:

   ```bash
   git clone https://github.com/<you>/<your-overlay>.git ~/dotfiles
   cd ~/dotfiles
   ```

2. **Add `dotfiles-core` as a submodule** at `.claude/dotfiles-core/` (replace `<repo-url>` with whichever mirror you use — see [the URL note](#quickstart) above):

   ```bash
   git submodule add <repo-url> .claude/dotfiles-core
   ```

3. **Copy the `install.sh` orchestrator** from the shipped skeleton fixture (strip the `.template` suffix):

   ```bash
   cp .claude/dotfiles-core/scripts/overlay-skeleton/install.sh.template install.sh
   chmod +x install.sh
   ```

   The fixture is the single source of truth for the orchestrator — copying it avoids drift between documentation and the actual file.

4. **Add overlay-specific content** alongside the submodule. Examples:
   - `.aliases.local` — shell aliases for your environment
   - `.claude/skills/<your-skill>/` — overlay-only skills (not in core)
   - `.claude/skill-fragments/<core-skill>/` + `.claude/overlay-fragments.yaml` — inject overlay-specific content into core skills via the [`lib-overlays.sh`](scripts/lib-overlays.sh) fragment system
   - `scripts/install-overlay.sh` — your overlay-specific install steps (Cursor mirroring, MCP server registration, machine-detection, etc.)

5. **Commit, push, install**:

   ```bash
   git add -A && git commit -m "Initial overlay setup"
   git push -u origin main
   bash install.sh
   ```

### Day-2: improving a universal skill

When you want to improve a skill that lives in `dotfiles-core`:

1. Edit the skill **inside the submodule** (use `/core-edit <skill>` in Claude Code — it scripts the cd-into-submodule, edit, commit, push, and pointer-bump dance):
2. Or do it manually:
   ```bash
   cd ~/dotfiles/.claude/dotfiles-core
   git checkout main
   # edit the skill, run tests, commit, push to dotfiles-core
   git push
   cd ~/dotfiles
   git add .claude/dotfiles-core
   git commit -m "chore(submodule): bump dotfiles-core to <new SHA>"
   git push
   bash install.sh
   ```

The submodule SHA pin is intentional — your overlay records exactly which version of `dotfiles-core` it consumes. Pull updates from upstream `dotfiles-core` whenever you choose, not automatically.

## Skills — 30+ universal workflow skills

| Skill | What it does |
|---|---|
| `/agent-stats` | Aggregate agent pipeline metrics: first-pass rate, classification distribution, health flags |
| `/aristotle-deconstructor` | First-principles deconstruction pipeline (Aristotle → Optimus → Cyrus) |
| `/babysit-prs` | Watch open PRs under `/loop` — one tick per invocation: watch CI, review, and (behind typed flags) fix / approve / merge behind a fail-closed gate |
| `/briefing` | Session-start situation report: sprint status, open PRs, CI, calendar, Slack signals |
| `/code-auditor` | Complexity-aware PR review router — auto-routes to Scout or Ranger |
| `/core-edit` | Edit a skill inside dotfiles-core from within an overlay repo |
| `/create-jira-ticket` | Create Jira tickets (Stories, Bugs, Tasks, Epics) via Atlassian MCP; batch repo-split sub-tasks with `blocks` links |
| `/create-tech-spec` | Generate a technical specification or design document |
| `/cyrus-tdd-engineer` | TDD implementation agent — Red-Green-Refactor with 80%+ coverage |
| `/doctor` | Health check: validates symlinks, CLI tools, MCP servers, plugins |
| `/dotfiles-sync` | Pull dotfiles updates and re-run install.sh |
| `/forge` | Five-stage sense-making + build pipeline (grill-me → PRD → plan → implement) |
| `/google-docs` | Create, read, and edit Google Docs with Markdown conversion |
| `/google-drive` | Search, upload, download, and share Google Drive files |
| `/grill-me` | Relentless interview to stress-test a plan or design |
| `/handoff` | Park the current session for a fresh one — captures typed rejections and next intent so the next session resumes with full context |
| `/lessons-review` | Surface cross-project lessons; gate promotion to system-wide guidance |
| `/mermaid-diagrams` | Convert Mermaid syntax to PNG via mmdc |
| `/metrics-emit` | Library skill — structured metrics event schema for pipeline skills |
| `/obligations` | Cross-session reminders: create, view, cancel, and evaluate |
| `/optimus-planner` | Detailed execution plan before implementation begins: sweeps for consumers, sibling paths, breaking inputs and fail-open defaults, a case table, and a fresh-context plan check before the gate |
| `/overlay-init` | Scaffold a new overlay or extend an existing one (add skill / fragment / context section) |
| `/performance-review` | Draft an evidence-backed self-review from Jira, GitHub, and tooling contributions into the company template |
| `/pr-create-from-commits` | Create a PR from recent commits, with the title and body written and checked to the repo's template and conventions (contributor docs, commitlint and CI title checks, recent merged PRs); Merge order section for repo-split PRs; evidence by change type and a hygiene check before the PR is created |
| `/ranger-reviewer` | Staff-level PR review: one finder per angle in parallel (correctness, breaking inputs, parity, fail-open, impact, tests, conventions), a coverage check that names any unread file or unrun angle and blocks a ready verdict (generated files are checked for hand edits only), an independent skeptic pass that tries to refute each finding, and a collapsed fix-detail block under inline comments (Opus-tier) |
| `/record-demo` | Record a background browser demo (choreographed cursor, captions, auto-trim) or a before/after pair, and embed it in the PR description |
| `/review-context` | Generate a per-project llms.txt for reviewer context |
| `/review-respond` | Post a per-review-round summary to a PR: each thread's outcome mapped to commits, extra commits, and test/lint/typecheck results at HEAD — summarize-only, approval-gated |
| `/scout-reviewer` | PR review with parallel analysis, confidence scoring and a collapsed fix-detail block under inline comments (Sonnet-tier) |
| `/self-evaluate` | Self-evaluate the dotfiles repo (overlay or core) for health and engineering quality |
| `/smart-compact` | Topic-aware /compact — choose what survives the context summary |
| `/smart-statusline` | Terminal statusline: model, cost, context usage bar |
| `/swarm-retro` | Analyze swarm runs for misclassifications and improvement opportunities |
| `/team-lead` | Domain coordinator for ticket-swarm (not user-invocable) |
| `/ticket-pickup` | Fetch a Jira ticket, enrich with codebase context, route to pipeline; detects multi-repo tickets and gates decomposition |
| `/ticket-swarm` | Batch-process Jira tickets with parallel agent pipelines; `repo:` labels route pipelines to registered checkouts |
| `/to-prd` | Synthesize conversation context into a structured PRD |

## Agents — 5 reasoning agents

| Agent | Role |
|---|---|
| **Aristotle** | First-principles deconstructor — strips assumptions before planning begins |
| **Optimus** | Planner — produces step-sequenced execution plans with a case table and evidence levels on its claims |
| **Cyrus** | TDD engineer — implements with strict Red-Green-Refactor discipline |
| **Ranger** | Staff-level reviewer — one angle in depth per launch, Opus-tier, approval-gated |
| **Scout** | PR reviewer — parallel analysis, confidence scoring, Sonnet-tier |

Each agent carries a role-guard block (generated by `scripts/role-guard-gen.sh`) that enforces strict boundaries: Cyrus never architects, Ranger never implements, Aristotle never plans.

## Shared infrastructure

- `_shared/role-guards/` — per-agent role-guard fragments, spliced into agent files by `role-guard-gen.sh`
- `_shared/reviewer-blocks/` — shared reviewer contract fragments (tone, anchoring, findings critique, verify-then-draft, review body format, intent and prior comments, fix detail), spliced into both reviewer SKILL.md files by `reviewer-blocks-gen.sh`
- `_shared/responsibility-boundaries.md` — canonical boundary table consumed by all 5 agents
- `_shared/agents-md/` — numbered fragments concatenated into AGENTS.md at install time
- `scripts/check-no-leakage.sh` + `scripts/pre-push.sh` — leakage gates: pre-commit scans the working tree (early warning); pre-push scans the publication set (every outgoing commit's tree and metadata). Token data is materialized outside the repo by an overlay installer — see PROTOCOL.md
- `scripts/lib-overlays.sh` — overlay-fragment registration and concatenation library
- `agent-memory-seeds/` — starter MEMORY.md files for each reasoning agent

## Publishing to a team skills repo

The reasoning pipeline (Aristotle → Optimus → Cyrus, Scout/Ranger behind
`code-auditor`, `forge` / `grill-me` / `to-prd` on the front end) can be
exported to a plain skills repository — one that ships only
`skills/<name>/SKILL.md` directories and is consumed by a skills CLI that knows
nothing about `~/.claude/agents`, workflows, `_shared/`, or `evals/`.

```bash
make export-skills TARGET=/path/to/team-skills-repo \
  EXPORT_ARGS='--owner-team my-team --owner-slack "#my-channel"'
make check-export  TARGET=/path/to/team-skills-repo EXPORT_ARGS='…'   # exit 1 on drift
bash scripts/check-portable-refs.sh /path/to/team-skills-repo/skills   # self-containment
```

`check-portable-refs.sh` also flags ticket keys whose project prefix is listed
in `~/.config/dotfiles-guard/portable-ticket-prefixes.txt` (one prefix per
line: letters, digits and underscores; `PORTABLE_TICKET_PREFIXES_FILE`
overrides the path). The list is local guard data, never committed; without it
that check is skipped with a notice. `make test` checks rendered bundles
against a fixture list only, so run the real-list check by hand before
publishing an export:

```bash
OUT="$(mktemp -d)" && bash scripts/export-skills.sh "$OUT" \
  --owner-team my-team --owner-slack '#my-channel' \
  && bash scripts/check-portable-refs.sh "$OUT/skills"; rm -rf "$OUT"
```

dotfiles-core stays canonical. `scripts/export-skills.sh` regenerates the nine
managed skill directories in the target (unmanaged skills are untouched) and
maintains a README table between `REASONING PIPELINE TABLE` sentinels. Each
exported skill is self-contained:

- **Agent definitions ride inside the skill** as `skills/<name>/agent.md`. The
  exported SKILL.md gains a *Launching the agent* section: use the registered
  subagent if the host lists it, else launch `general-purpose` primed with
  `agent.md`. `scripts/install-agent.sh` registers the agent for users who
  want the pinned model, `maxTurns`, and memory.
- **Shared assets are duplicated per skill** (`references/agent-turn-cap-warning.md`,
  handoff schemas, `review-heuristics.md`, the `code-auditor-score` workflow)
  so a single-skill install still works.
- **Core-only content is marked at the edit site.** Wrap it in
  `<!-- BEGIN CORE-ONLY -->` … `<!-- END CORE-ONLY -->` (dropped on export) and
  supply a portable alternative inside `<!-- PORTABLE-ONLY … -->` (unwrapped on
  export). Both are HTML comments, so core rendering is unchanged. Path and
  phrase rewrites for `~/.claude`-only references live in the script's
  `_sed_program` table. Templates for the inserted sections live in
  `.claude/_shared/portable/`.

No company-specific strings belong in core: install hints in the exported
text are generic, and owner metadata arrives only via `EXPORT_ARGS`.

## Contributing

PRs welcome. Contributions must stay universal — no company- or workspace-specific identifiers. Enforcement is layered: a pre-commit hook gives a fast working-tree warning, and a pre-push gate scans every outgoing commit (trees, author/committer identity, messages). The token data behind these checks is intentionally not part of this repo; on machines without it the checks skip cleanly, and CI shows the company-token scan as a skipped step.

Run `make test` before opening a PR. All 1343 tests must pass.

## License

MIT — Copyright (c) 2026 dotfiles-core contributors. See [LICENSE](LICENSE).
