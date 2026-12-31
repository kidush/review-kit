#!/usr/bin/env bash
# Installs review-gate, the require-pre-pr hook, the reviewers, and the pre-pr skill for Claude Code, Pi, and Antigravity.
# With --opencode, installs the OpenCode skill, reviewers, and command instead.
# Idempotent: re-running updates changed files and reports unchanged ones.
# Use this or the review-kit plugin, not both: both together give two copies of the agent and skill.
set -euo pipefail
KIT="$(cd "$(dirname "$0")" && pwd)"
BIN_DIR="${BIN_DIR:-$HOME/.local/bin}"
AGENT_DIR="${AGENT_DIR:-$HOME/.claude/agents}"
SKILL_DIR="${SKILL_DIR:-$HOME/.agents/skills}"
CLAUDE_SKILL_DIR="${CLAUDE_SKILL_DIR:-$HOME/.claude/skills}"
CLAUDE_COMMAND_DIR="${CLAUDE_COMMAND_DIR:-$(dirname "$CLAUDE_SKILL_DIR")/commands}"
PI_PROMPT_DIR="${PI_PROMPT_DIR:-${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}/prompts}"
OPENCODE_DIR="${OPENCODE_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/opencode}"

if (( $# > 1 )) || [[ $# == 1 && "$1" != --opencode ]]; then
  echo "Usage: $0 [--opencode]" >&2
  exit 2
fi

put() { # src dst mode
  local src="$1" dst="$2" mode="$3"
  mkdir -p "$(dirname "$dst")"
  if [ -f "$dst" ] && cmp -s "$src" "$dst"; then echo "unchanged  $dst"
  else
    local verb=installed; [ -f "$dst" ] && verb=updated
    cp "$src" "$dst.tmp.$$" && chmod "$mode" "$dst.tmp.$$" && mv "$dst.tmp.$$" "$dst"
    echo "$verb  $dst"
  fi
}

# put_kit src dst mode: like put, but keep a file at dst that review-kit did not write.
# Every file installed this way names review-kit, so an earlier review-kit copy is still updated.
put_kit() {
  local src="$1" dst="$2"
  if [ -f "$dst" ] && ! cmp -s "$src" "$dst" && ! grep -q review-kit "$dst"; then
    echo "skipped  $dst (exists and is not a review-kit file; remove it to install)"
  else put "$@"
  fi
}

put_skill() {
  local directory=$1 file
  for file in SKILL.md workflow.md pi-reviewers.sh; do
    put_kit "$KIT/skills/pre-pr/$file" "$directory/$file" 644
  done
  put_kit "$KIT/agents/staff-reviewer.md" "$directory/staff-reviewer.md" 644
}

path_note() {
  case ":$PATH:" in *":$BIN_DIR:"*) ;; *) echo "note: $BIN_DIR is not on PATH; add: export PATH=\"$BIN_DIR:\$PATH\"" ;; esac
}

put "$KIT/review-gate" "$BIN_DIR/review-gate" 755
if [[ ${1:-} == --opencode ]]; then
  if [ -L "$OPENCODE_DIR/skills/pre-pr" ]; then
    echo "skipped  $OPENCODE_DIR/skills/pre-pr (is a symlink to $(readlink "$OPENCODE_DIR/skills/pre-pr"); remove it to install)"
  else
    put_skill "$OPENCODE_DIR/skills/pre-pr"
  fi
  put_kit "$KIT/opencode/agents/staff-reviewer.md" "$OPENCODE_DIR/agents/staff-reviewer.md" 644
  put_kit "$KIT/opencode/agents/requirements-reviewer.md" "$OPENCODE_DIR/agents/requirements-reviewer.md" 644
  put_kit "$KIT/opencode/commands/review-loop.md" "$OPENCODE_DIR/commands/review-loop.md" 644
  path_note
  exit
fi
put "$KIT/hooks/require-pre-pr.sh" "$BIN_DIR/require-pre-pr" 755
put "$KIT/agents/staff-reviewer.md" "$AGENT_DIR/staff-reviewer.md" 644
put_kit "$KIT/agents/review-loop-reviewer.md" "$AGENT_DIR/review-loop-reviewer.md" 644
put_kit "$KIT/commands/review-loop.md" "$CLAUDE_COMMAND_DIR/review-loop.md" 644
put_kit "$KIT/pi/prompts/review-loop.md" "$PI_PROMPT_DIR/review-loop.md" 644

# link dst target: create the symlink, or leave anything else at dst alone.
link() {
  local dst="$1" target="$2"
  if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$target" ]; then echo "unchanged  $dst"
  elif [ -e "$dst" ] || [ -L "$dst" ]; then
    echo "skipped  $dst (exists and is not a link to $target; remove it to install)"
    echo "note: /review-loop needs workflow.md from the review-kit pre-pr skill at $dst"
  else mkdir -p "$(dirname "$dst")" && ln -s "$target" "$dst" && echo "linked  $dst -> $target"
  fi
}
if [ -L "$SKILL_DIR/pre-pr" ]; then
  echo "skipped  $SKILL_DIR/pre-pr (is a symlink to $(readlink "$SKILL_DIR/pre-pr"); remove it to install)"
  echo "note: /review-loop needs workflow.md from the review-kit pre-pr skill; install it there or remove the link"
else
  put_skill "$SKILL_DIR/pre-pr"
fi
link "$CLAUDE_SKILL_DIR/pre-pr" "$SKILL_DIR/pre-pr"

path_note
echo "Per project: copy a .review-gate.sh (see examples/) and a REVIEW.md to the repo root."
echo "To block gh pr create until /pre-pr passed, see \"Require the review before a PR\" in the README."
