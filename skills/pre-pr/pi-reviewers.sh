#!/usr/bin/env bash
set -euo pipefail
# review-kit: runs the two Pi reviewers of the pre-PR workflow in parallel and prints both reports.

if [[ $# != 2 || ! -s $1 || ! -s $2 ]]; then
  echo "Usage: $0 <staff-brief-file> <requirements-brief-file>" >&2
  exit 2
fi

reports=$(mktemp -d "${TMPDIR:-/tmp}/pre-pr.XXXXXX")
staff_pid= requirements_pid=
cleanup() {
  [[ -n $staff_pid ]] && kill "$staff_pid" 2>/dev/null || true
  [[ -n $requirements_pid ]] && kill "$requirements_pid" 2>/dev/null || true
  rm -f -- "$reports"/{staff,requirements}.{out,err}
  rmdir -- "$reports"
}
trap cleanup EXIT
trap 'exit 130' INT TERM
model=${REVIEW_KIT_PI_MODEL:-openai/gpt-6.3-astra:high}

review() {
  exec pi --print --no-session --no-extensions --no-mcp --no-skills --no-prompt-templates \
    --no-context-files --tools read,grep,find,ls --model "$model" < "$1"
}

review "$1" > "$reports/staff.out" 2> "$reports/staff.err" &
staff_pid=$!
review "$2" > "$reports/requirements.out" 2> "$reports/requirements.err" &
requirements_pid=$!

status=0
report() {
  local role=$1 pid=$2 result=0
  wait "$pid" || result=$?
  [[ $role == staff ]] && staff_pid= || requirements_pid=
  printf '\n=== %s reviewer (exit %s) ===\n' "$role" "$result"
  cat "$reports/$role.out"
  cat "$reports/$role.err" >&2
  if (( result != 0 )) || [[ ! -s $reports/$role.out ]]; then
    status=1
  fi
}

report staff "$staff_pid"
report requirements "$requirements_pid"
exit "$status"
