#!/usr/bin/env bash
# PreToolUse hook: block `gh pr create` (or its alias `gh pr new`) until the pre-pr skill has passed for HEAD.
# Supports both Claude Code (`tool_input.command`, stderr + exit 2) and Antigravity (`toolCall.args.CommandLine`,
# JSON `{"decision":"allow"|"deny"}` on stdout + exit 0).
# It catches an agent that forgot the review. It is not a gate against a deliberate bypass: `gh api`, an alias or
# writing the marker without a review get past it. Where telling the checkout apart would mean parsing shell, it
# fails closed.
# Matching is deliberately loose: any gh/gh-axi word followed by `pr create|new` in the same command segment,
# quoted or not. The PR command runs as its own command, or right after one `cd <absolute path> &&`, so the hook
# checks the checkout it runs in. Anything else before it, a commit message that mentions it included, is blocked.

input=$(cat)

agy=0
if [[ "$input" == *'"toolCall"'* ]]; then
  if [[ "$input" != *'"tool_input"'* ]]; then
    agy=1
  elif command -v jq >/dev/null && jq -e 'has("toolCall") and (has("tool_input") | not)' <<<"$input" >/dev/null 2>&1; then
    agy=1
  fi
fi

allow() {
  if (( agy )); then
    printf '{"decision":"allow"}\n'
  fi
  exit 0
}

deny() {
  local msg="$1"
  if (( agy )); then
    if command -v jq >/dev/null; then
      jq -nc --arg reason "$msg" '{"decision":"deny","reason":$reason}'
    else
      printf '{"decision":"deny","reason":"The require-pre-pr hook needs jq to check PR commands. Install jq."}\n'
    fi
    exit 0
  fi
  echo "$msg" >&2
  exit 2
}

# Cheap pre-check without spawning a process: skip input that cannot hold `gh ... pr ... create` or `... new`.
# It runs on raw JSON, where flags, quotes and escaped line breaks can sit between the words.
precheck="gh.*pr.*(create|new)"
[[ "$input" =~ $precheck ]] || allow

if ! command -v jq >/dev/null; then
  deny "The require-pre-pr hook needs jq to check PR commands. Install jq."
fi

# Verify format with parsed JSON keys so a literal `"toolCall"` inside a Claude command cannot flip agy=1.
# Check the negative condition so malformed JSON keeps agy=1 and fails closed with JSON in Antigravity.
if (( agy )) && jq -e 'has("tool_input") or (has("toolCall") | not)' <<<"$input" >/dev/null 2>&1; then
  agy=0
fi

# jq joins line continuations and makes each line its own segment: bash substitutions are quadratic on long input.
if ! cmd=$(jq -r '(.toolCall.args.CommandLine // .tool_input.command // empty) | gsub("\\\\\n"; " ") | gsub("\n"; ";")' <<<"$input" 2>/dev/null); then
  deny "The require-pre-pr hook could not parse the PreToolUse payload."
fi
body_file="Put a PR body in a file and pass it with --body-file."
# Flags such as `-R owner/repo`, `-Rowner/repo` or `--repo=owner/repo` may also sit between `pr` and `create`.
# A flag is one word that starts with `-`, and its value cannot, so a long run of flags matches in linear time.
pattern="(^|[^[:alnum:]_.-])['\"]?(gh|gh-axi)['\"]?[[:space:]]([^;&|]*[[:space:]])?['\"]?pr['\"]?[[:space:]]+(-[^[:space:];&|]*([[:space:]]+[^[:space:];&|-][^[:space:];&|]*)?[[:space:]]+)*['\"]?(create|new)(\$|[^[:alnum:]_-])"
[[ "$cmd" =~ $pattern ]] || allow
# The match is linear, but splitting a long command around it is quadratic in bash, so a long PR command is
# blocked unread.
if (( ${#cmd} > 16384 )); then
  deny "The command is too long to check for a PR command. $body_file"
fi
# Keep the boundary character the pattern matched before gh, so the prefix ends where the gh word starts.
prefix=${cmd%%"${BASH_REMATCH[0]}"*}${BASH_REMATCH[1]}
rest=${cmd#*"${BASH_REMATCH[0]}"}

reword="If the command only mentions opening a PR (e.g. in a commit message, a PR body or another gh command's text), reword it. $body_file"
own_command="Run gh pr create as its own command, optionally right after \`cd <absolute path> &&\`, so the hook can tell which checkout the PR comes from. $reword"

dir_from_input=$(jq -r 'if (.cwd // "") != "" then .cwd elif (.workspacePaths[0]? // "") != "" then .workspacePaths[0] else empty end' <<<"$input" 2>/dev/null)
if [[ -n "$dir_from_input" ]]; then
  cd "$dir_from_input" 2>/dev/null || { (( ! agy )) && [[ -n "${CLAUDE_PROJECT_DIR:-}" ]] && cd "$CLAUDE_PROJECT_DIR" 2>/dev/null; } || \
    deny "Found no directory to check for a /pre-pr pass. Open the PR from the checkout. $reword"
elif (( ! agy )) && [[ -n "${CLAUDE_PROJECT_DIR:-}" ]]; then
  cd "$CLAUDE_PROJECT_DIR" 2>/dev/null || \
    deny "Found no directory to check for a /pre-pr pass. Open the PR from the checkout. $reword"
elif (( agy )); then
  deny "Found no directory to check for a /pre-pr pass. Open the PR from the checkout. $reword"
fi
# The one prefix allowed before the PR command: `cd` to a literal absolute path, which no shell expansion can change.
cd_prefix='^[[:space:]]*cd[[:space:]]+("(/[^"$`\\]*)"|'\''(/[^'\'']*)'\''|(/[^][:space:];&|<>(){}$`'\''"\\]*))[[:space:]]*&&[[:space:]]*['\''"]?$'
empty_prefix='^[[:space:]]*['\''"]?$'
if [[ "$rest" =~ $pattern ]]; then
  deny "$own_command"
elif [[ "$prefix" =~ $cd_prefix ]]; then
  dir=${BASH_REMATCH[2]}${BASH_REMATCH[3]}${BASH_REMATCH[4]}
  if ! cd "$dir" 2>/dev/null; then
    deny "$dir is not a directory, so there is no /pre-pr pass to check. $reword"
  fi
elif ! [[ "$prefix" =~ $empty_prefix ]]; then
  deny "$own_command"
fi

# A check runs only rev-parse, with fsmonitor off: a repository's fsmonitor command or filter would otherwise run
# before the user approves the call.
if ! { read -r head && read -r git_dir; } < <(git -c core.fsmonitor=false rev-parse HEAD --git-dir 2>/dev/null); then
  deny "$PWD is not a git checkout, so there is no /pre-pr pass to check. Open the PR from the checkout. $reword"
fi

if [[ "$(cat "$git_dir/pre-pr-passed" 2>/dev/null)" != "$head" ]]; then
  deny "No passing /pre-pr review for ${head:0:7}. Run the pre-pr skill first. $reword"
fi

allow
