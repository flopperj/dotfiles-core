#!/usr/bin/env bats
# Routing test for the /babysit-prs skill: a /loop-driven PR watcher.
#
# Belt-and-suspenders alongside the generic skill-routing-parity.bats. This
# file pins the concrete routing wiring textually so a future edit cannot
# silently drop the name-prefix row or one of the four advertised trigger
# phrases. It mirrors tests/forge-routing.bats.
#
# NOTE (RED until regeneration): the name-prefix + trigger rows are authored
# in the _shared/claude-md/ fragments (10-agent-routing.md, 20-trigger-skills.md).
# Those fragments are the SOURCE; .claude/CLAUDE.md.generated is the RENDERED
# output. These tests read the generated file, so they will be RED until a
# later step runs `bash scripts/pre-commit.sh` to regenerate CLAUDE.md.generated.
# Once regeneration lands, they turn GREEN with no edit required here.
#
# Run with: bats tests/babysit-routing.bats

# Note: we do NOT load 'test_helper' here because SKILLS_DIR and CLAUDE_MD
# must be set after DOTFILES_DIR is resolved in setup(), not at parse time.
# This mirrors the pattern used in skill-routing-parity.bats and forge-routing.bats.

setup() {
    TEST_HOME="$(mktemp -d)"
    ORIG_HOME="$HOME"
    export HOME="$TEST_HOME"
    if [ "$HOME" = "$ORIG_HOME" ] || [ -z "$HOME" ] || [ "$HOME" = "/" ]; then
        echo "FATAL: HOME isolation failed" >&2
        exit 99
    fi
    export DOTFILES_DIR
    DOTFILES_DIR="$(realpath "$BATS_TEST_DIRNAME/..")"
    export SKILLS_DIR="$DOTFILES_DIR/.claude/skills"
    # In dotfiles-core the rendered file is CLAUDE.md.generated; in the overlay
    # it is CLAUDE.md.  Accept whichever form is present.
    if [ -f "$DOTFILES_DIR/.claude/CLAUDE.md" ]; then
        export CLAUDE_MD="$DOTFILES_DIR/.claude/CLAUDE.md"
    else
        export CLAUDE_MD="$DOTFILES_DIR/.claude/CLAUDE.md.generated"
    fi
    export BABYSIT_SKILL_MD="$SKILLS_DIR/babysit-prs/SKILL.md"
    export PATH="$BATS_TEST_DIRNAME/stubs:$PATH"
}

teardown() {
    export HOME="$ORIG_HOME"
    rm -rf "$TEST_HOME"
}

@test "babysit-prs SKILL.md exists with required frontmatter" {
    [ -f "$BABYSIT_SKILL_MD" ] || {
        echo "Expected $BABYSIT_SKILL_MD to exist"
        return 1
    }

    grep -q "^name: babysit-prs$" "$BABYSIT_SKILL_MD" || {
        echo "Expected 'name: babysit-prs' in frontmatter"
        return 1
    }

    grep -q "^user-invocable:[[:space:]]*true" "$BABYSIT_SKILL_MD" || {
        echo "Expected 'user-invocable: true' in frontmatter"
        return 1
    }
}

@test "babysit-prs name-prefix row is wired into CLAUDE.md" {
    [ -f "$CLAUDE_MD" ] || skip "CLAUDE.md(.generated) not present"

    # The name-prefix row from _shared/claude-md/10-agent-routing.md.
    # Matches the '**Babysit, ...**' cell mapped to the /babysit-prs command.
    grep -qF -- "**Babysit, ...**" "$CLAUDE_MD" || {
        echo "Expected the '**Babysit, ...**' name-prefix row in CLAUDE.md"
        echo "(add it to _shared/claude-md/10-agent-routing.md and regenerate)"
        return 1
    }

    grep -qF -- "/babysit-prs" "$CLAUDE_MD" || {
        echo "Expected the '/babysit-prs' command reference in CLAUDE.md"
        return 1
    }
}

@test "babysit-prs advertised trigger phrases are wired into CLAUDE.md" {
    [ -f "$CLAUDE_MD" ] || skip "CLAUDE.md(.generated) not present"

    local phrases=(
        "watch my PR"
        "babysit this PR"
        "watch these PRs and merge when green"
        "watch a channel for PRs"
    )

    local missing=()
    for phrase in "${phrases[@]}"; do
        # Case-insensitive word-boundary match, same semantics as
        # skill-routing-parity.bats.
        if ! grep -qiwF -- "$phrase" "$CLAUDE_MD"; then
            missing+=("$phrase")
        fi
    done

    if [ "${#missing[@]}" -gt 0 ]; then
        echo "babysit-prs trigger phrases not wired into CLAUDE.md:"
        printf '  - "%s"\n' "${missing[@]}"
        echo "(add them to _shared/claude-md/20-trigger-skills.md and regenerate)"
        return 1
    fi
}

@test "the Actor reads an unfinished review as a hold, never as a blocker to fix" {
    local p flat
    flat="$(tr '\n' ' ' <"$BABYSIT_SKILL_MD" | tr -s ' ')"
    for p in '[review-incomplete]' 'leave it out of `blockers` and out of the fingerprints' \
        'is never fixable' 'HOLD:review-incomplete' \
        'Scout never writes the entry, so a Scout report is complete' 'or its documentation-only line' \
        'does not start with a hold entry' 'A hold entry is the first entry of that section' \
        "the same words quoted inside a finding are that finding's text" \
        'store the entry'"'"'s text after its opening sentence, word for word' \
        'set `complete = false` and `incomplete = "no review result"`' \
        '`person` only when the text says `A review can clear: nothing`, and `review` for anything else, `no review result` and a record written in an older form included' \
        'For `person`: a second review writes the same line, so none is offered' \
        'The loop never approves or merges a held PR and never clears the hold at the same SHA'; do
        grep -qF -- "$p" <<<"$flat" || { echo "missing: $p"; return 1; }
    done
    [ "$(grep -c '"review_complete": true' "$BABYSIT_SKILL_MD")" -eq 2 ] || return 1
    local schema="$SKILLS_DIR/babysit-prs/data/state-schema.json"
    grep -qF 'stands for the whole change' "$schema" || return 1
    jq -er '.["$schema_notes"].per_pr_record.last_review.incomplete' "$schema" | grep -qF "A review can clear: nothing" || return 1
    jq -er '.["$schema_notes"].per_pr_record.last_review.sha' "$schema" | grep -qF 'decided by the Step 5 table' || return 1
    ! jq -er '.["$schema_notes"].per_pr_record.last_review.sha' "$schema" | grep -qF 'Re-review only when' || return 1
    for p in 'and its Merge Readiness is not `INCOMPLETE` or `DELTA ONLY`, whatever the Blockers section holds' \
        'With one of those two verdicts and no hold entry, set `complete = false` and store the verdict word as `last_review.incomplete`' \
        'a verdict of `INCOMPLETE` or `DELTA ONLY`, or no report → false' \
        'Set `last_review.complete = true` only when the reviewer returned its report' \
        'review_valid_for_head, review_complete, human_changes_requested' \
        '`review_complete` is `last_review.complete` for the current head SHA. Pass `true` only when it is stored as `true`; the gate holds on anything else, an absent field included'; do
        grep -qF -- "$p" <<<"$flat" || { echo "missing: $p"; return 1; }
    done
    jq -er '.["$schema_notes"].per_pr_record.last_review.complete' "$schema" | grep -qF 'its verdict is not INCOMPLETE or DELTA ONLY' || return 1
    jq -er '.["$schema_notes"].per_pr_record.last_review.incomplete' "$schema" | grep -qF 'the verdict word when the verdict is INCOMPLETE or DELTA ONLY and no entry was written'
}

@test "the Actor runs the review in its own context" {
    local p flat
    flat="$(tr '\n' ' ' <"$BABYSIT_SKILL_MD" | tr -s ' ')"
    for p in 'invoke the `/code-auditor` skill in this context, in autonomous mode, not wrapped in a subagent' \
        '**When this context cannot launch agents**' 'the review in its own context, the fix in a subagent' \
        'The auditor forwards `autonomous` to the reviewer it runs' \
        'For `HOLD:not-clean-review-incomplete`, report as Step 5 § A held review says'; do
        grep -qF -- "$p" <<<"$flat" || { echo "missing: $p"; return 1; }
    done
    for p in 'composes the reviewer as a subagent' 'composes the existing agents as subagents'; do
        ! grep -qF -- "$p" <<<"$flat" || { echo "old wording: $p"; return 1; }
    done
}

@test "whether to review is one table, and an unfinished review is not repeated at the same SHA unless asked" {
    local p flat
    flat="$(tr '\n' ' ' <"$BABYSIT_SKILL_MD" | tr -s ' ')"
    for p in '| it has no `complete` field (written before the field existed) | yes, at this SHA |' \
        '| `complete` is `false` | no.' '| `complete` is `true` | no. Reuse `last_review.blockers`' \
        'set `last_review.sha` to an empty string' \
        '(§ A held review)' \
        '### Step 5 (ACTOR): Review — only when the table below says so' \
        'Review run only when the Step 5 table says so'; do
        grep -qF -- "$p" <<<"$flat" || { echo "missing: $p"; return 1; }
    done
    ! grep -qF 'Review this tick iff **both**' <<<"$flat" || return 1
    for p in '| none, or `transition_kind` is `newly_discovered` | yes |' \
        '| its `sha` differs from `head_sha` (a `new_commit`, or the user asked for this SHA to be reviewed again: § A held review) | yes |'; do
        grep -qF -- "$p" <<<"$flat" || { echo "missing: $p"; return 1; }
    done
}

@test "the gate facts are JSON booleans, and a look-alike value is read in the direction that holds" {
    local p flat
    flat="$(tr '\n' ' ' <"$BABYSIT_SKILL_MD" | tr -s ' ')"
    for p in 'own PR, or an `authored_by_me` that is anything but the JSON boolean `false`, `null` or absent' \
        'a value that is not one is read in the direction that holds, so the string `"true"` is not true for a review fact or for the blast radius, and is not false for `auto-approve?`, which then skips the approval' \
        '`draft`, `human_changes_requested` and the four engagement signals of Step 4 are JSON booleans too, read the other way: every gate that reads them holds on any value but `false`, `null` or an absent field, so `1` or the string `"false"` holds, except `rearm?`, which compares `draft` as text to spot a draft turning ready and holds nothing'; do
        grep -qF -- "$p" <<<"$flat" || { echo "missing: $p"; return 1; }
    done
    ! grep -qF 'the gate reads the string `"true"` as not true' <<<"$flat"
}
