#!/usr/bin/env bash
# Offline tests for the pre-pr skill and the plugin packaging (no model calls, no network).
# Covers: install.sh (fresh, idempotent, preserves existing skill links), the Pi reviewer helper
# against a stub pi, model selection, the bin/
# symlink the plugin puts on PATH, and `claude plugin validate --strict` when claude is installed.
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
SKILL="$ROOT/skills/pre-pr/SKILL.md"
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
FAILED=0
ok() { printf 'ok    %s\n' "$1"; }
bad() { printf 'BAD   %s\n' "$1"; shift; for l in "$@"; do printf '        %s\n' "$l"; done; FAILED=1; }
check() { local name="$1"; shift; if "$@"; then ok "$name"; else bad "$name"; fi; }

# ---------- install.sh ----------
inst() { HOME="$W/home" BIN_DIR="$W/h/bin" AGENT_DIR="$W/h/agents" SKILL_DIR="$W/h/agents-skills" \
  CLAUDE_SKILL_DIR="$W/h/claude-skills" CLAUDE_COMMAND_DIR="$W/h/claude-commands" \
  PI_PROMPT_DIR="$W/h/pi-prompts" "$ROOT/install.sh"; }
out=$(inst 2>&1); rc=$?
check "install: exits 0" test "$rc" = 0
check "install: skill copied" cmp -s "$SKILL" "$W/h/agents-skills/pre-pr/SKILL.md"
check "install: claude skill link" test "$(readlink "$W/h/claude-skills/pre-pr")" = "$W/h/agents-skills/pre-pr"
check "install: gate executable" test -x "$W/h/bin/review-gate"
check "install: hook executable" test -x "$W/h/bin/require-pre-pr"
check "install: shared workflow copied" cmp -s "$ROOT/skills/pre-pr/workflow.md" "$W/h/agents-skills/pre-pr/workflow.md"
check "install: Claude shortcut uses Opus" grep -qx 'model: opus' "$W/h/claude-commands/review-loop.md"
check "install: Claude reviewers use Fable" grep -qx 'model: fable' "$W/h/agents/review-loop-reviewer.md"
check "install: Pi shortcut copied" cmp -s "$ROOT/pi/prompts/review-loop.md" "$W/h/pi-prompts/review-loop.md"
check "install: staff prompt beside workflow" cmp -s "$ROOT/agents/staff-reviewer.md" "$W/h/agents-skills/pre-pr/staff-reviewer.md"
for f in SKILL.md workflow.md pi-reviewers.sh staff-reviewer.md; do
  check "install: claude link reaches $f" test -f "$W/h/claude-skills/pre-pr/$f"
done
check "install: Pi helper copied" cmp -s "$ROOT/skills/pre-pr/pi-reviewers.sh" "$W/h/agents-skills/pre-pr/pi-reviewers.sh"
out=$(inst 2>&1)
if grep -qE '^(installed|updated|linked) ' <<<"$out"; then bad "install: second run changes nothing" "$out"; else ok "install: second run changes nothing"; fi
rm -rf "$W/h"; mkdir -p "$W/h/claude-skills/pre-pr"; echo mine > "$W/h/claude-skills/pre-pr/SKILL.md"
mkdir -p "$W/other"; mkdir -p "$W/h/agents-skills"; ln -s "$W/other" "$W/h/agents-skills/pre-pr"
out=$(inst 2>&1); rc=$?
check "install: exits 0 with existing paths" test "$rc" = 0
check "install: keeps an existing claude skill dir" grep -qx mine "$W/h/claude-skills/pre-pr/SKILL.md"
check "install: keeps an existing skill symlink" test "$(readlink "$W/h/agents-skills/pre-pr")" = "$W/other"
check "install: nothing written through the symlink" test ! -e "$W/other/SKILL.md"
if [ "$(grep -c '^skipped ' <<<"$out")" = 2 ] && grep -q '^note: /review-loop needs workflow.md' <<<"$out"; then ok "install: reports both skips"; else bad "install: reports both skips" "$out"; fi

rm -rf "$W/h"; mkdir -p "$W/h/claude-commands" "$W/h/pi-prompts"
echo mine > "$W/h/claude-commands/review-loop.md"; echo mine > "$W/h/pi-prompts/review-loop.md"
out=$(inst 2>&1); rc=$?
check "install: exits 0 with foreign commands" test "$rc" = 0
check "install: keeps a foreign Claude command" grep -qx mine "$W/h/claude-commands/review-loop.md"
check "install: keeps a foreign Pi prompt" grep -qx mine "$W/h/pi-prompts/review-loop.md"
printf 'old review-kit command\n' > "$W/h/claude-commands/review-loop.md"
inst >/dev/null 2>&1
check "install: updates an earlier review-kit command" cmp -s "$ROOT/commands/review-loop.md" "$W/h/claude-commands/review-loop.md"
check "install: usage error on unknown flag" bash -c '"$1" --bogus >/dev/null 2>&1; test $? = 2' _ "$ROOT/install.sh"
check "install: fake HOME untouched" test ! -e "$W/home"

inst_opencode() { HOME="$W/home" BIN_DIR="$W/opencode-bin" OPENCODE_DIR="$W/opencode" AGENT_DIR="$W/no-claude" \
  "$ROOT/install.sh" --opencode; }
out=$(inst_opencode 2>&1); rc=$?
check "OpenCode install: exits 0" test "$rc" = 0
check "OpenCode install: skill copied" cmp -s "$SKILL" "$W/opencode/skills/pre-pr/SKILL.md"
check "OpenCode install: workflow copied" cmp -s "$ROOT/skills/pre-pr/workflow.md" "$W/opencode/skills/pre-pr/workflow.md"
check "OpenCode install: shared prompt copied" cmp -s "$ROOT/agents/staff-reviewer.md" "$W/opencode/skills/pre-pr/staff-reviewer.md"
check "OpenCode install: command copied" cmp -s "$ROOT/opencode/commands/review-loop.md" "$W/opencode/commands/review-loop.md"
for reviewer in staff-reviewer requirements-reviewer; do
  check "OpenCode install: $reviewer copied" cmp -s "$ROOT/opencode/agents/$reviewer.md" "$W/opencode/agents/$reviewer.md"
done
check "OpenCode install: leaves Claude alone" test ! -e "$W/no-claude"
check "OpenCode install: leaves HOME alone" test ! -e "$W/home"
rm -rf "$W/opencode"; mkdir -p "$W/opencode/agents" "$W/other-oc" "$W/opencode/skills"
echo mine > "$W/opencode/agents/staff-reviewer.md"; ln -s "$W/other-oc" "$W/opencode/skills/pre-pr"
inst_opencode >/dev/null 2>&1
check "OpenCode install: keeps a foreign staff reviewer" grep -qx mine "$W/opencode/agents/staff-reviewer.md"
check "OpenCode install: nothing written through a skill symlink" test -z "$(ls "$W/other-oc")"
rm -rf "$W/opencode"; mkdir -p "$W/opencode/skills/pre-pr"; echo mine > "$W/opencode/skills/pre-pr/SKILL.md"
inst_opencode >/dev/null 2>&1
check "OpenCode install: keeps a foreign skill file" grep -qx mine "$W/opencode/skills/pre-pr/SKILL.md"
for f in SKILL.md workflow.md pi-reviewers.sh; do
  check "kit file names review-kit: $f" grep -q review-kit "$ROOT/skills/pre-pr/$f"
done
for f in agents/staff-reviewer.md agents/review-loop-reviewer.md commands/review-loop.md pi/prompts/review-loop.md \
  opencode/agents/staff-reviewer.md opencode/agents/requirements-reviewer.md opencode/commands/review-loop.md; do
  check "kit file names review-kit: $f" grep -q review-kit "$ROOT/$f"
done
out=$(inst_opencode 2>&1); rc=$?
if [ "$rc" = 0 ] && ! grep -qE '^(installed|updated) ' <<<"$out"; then
  ok "OpenCode install: second run changes nothing"
else
  bad "OpenCode install: second run changes nothing" "$out"
fi

# ---------- Pi helper against a stub pi ----------
mkdir -p "$W/stub"
cat > "$W/stub/pi" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$(mktemp "$FAKE_PI_LOG/call.XXXXXX")"
if [[ ${FAKE_PI_EMPTY:-0} != 1 ]]; then
  cat
fi
echo "stub stderr" >&2
exit "${FAKE_PI_EXIT:-0}"
EOF
chmod +x "$W/stub/pi"
printf 'Staff brief\n' > "$W/staff.txt"
printf 'Requirements brief\n' > "$W/requirements.txt"
pi_run() {
  mkdir -p "$W/log$1"
  PATH="$W/stub:$PATH" TMPDIR="$W" FAKE_PI_LOG="$W/log$1" FAKE_PI_EXIT="$2" FAKE_PI_EMPTY="${3:-0}" \
    bash "$ROOT/skills/pre-pr/pi-reviewers.sh" "$W/staff.txt" "$W/requirements.txt"
}
out=$(pi_run ok 0 2>"$W/pi.err"); rc=$?
check "pi: succeeds when both reviewers return reports" test "$rc" = 0
check "pi: two processes started" test "$(ls "$W/logok" | wc -l | tr -d ' ')" = 2
check "pi: staff prompt reaches reviewer" grep -qx 'Staff brief' <<<"$out"
check "pi: requirements prompt reaches reviewer" grep -qx 'Requirements brief' <<<"$out"
check "pi: stderr kept apart" grep -q 'stub stderr' "$W/pi.err"
for args in "$W"/logok/*; do
  for f in --print --no-session --no-extensions --no-mcp --no-skills --no-prompt-templates \
    --no-context-files --model openai/gpt-6.3-astra:high read,grep,find,ls; do
    check "pi: passes $f" grep -Fqx -- "$f" "$args"
  done
done
out=$(pi_run fail 3 2>/dev/null); rc=$?
check "pi: reviewer failure makes the run incomplete" test "$rc" = 1
check "pi: failure status for each reviewer is reported" test "$(grep -c 'exit 3)' <<<"$out")" = 2
out=$(pi_run empty 0 1 2>/dev/null); rc=$?
check "pi: empty reports make the run incomplete" test "$rc" = 1
out=$(REVIEW_KIT_PI_MODEL=openai/custom:low pi_run custom 0 2>/dev/null); rc=$?
for args in "$W"/logcustom/*; do
  check "pi: reviewer model can be overridden" grep -Fqx 'openai/custom:low' "$args"
done
mkdir -p "$W/slowstub"
printf '#!/usr/bin/env bash\nif grep -q fast; then echo done; exit 0; fi\nexec sleep 30\n' > "$W/slowstub/pi"; chmod +x "$W/slowstub/pi"
echo slow > "$W/slow.txt"; echo fast > "$W/fast.txt"; mkdir -p "$W/sigtmp"
PATH="$W/slowstub:$PATH" TMPDIR="$W/sigtmp" bash "$ROOT/skills/pre-pr/pi-reviewers.sh" "$W/slow.txt" "$W/fast.txt" >/dev/null 2>&1 &
sigpid=$!; sleep 1; kill -TERM "$sigpid"; wait "$sigpid"; sigrc=$?
check "pi: TERM exits 130" test "$sigrc" = 130
check "pi: TERM removes the report folder" test -z "$(ls "$W/sigtmp")"
check "pi: report folder removed" test -z "$(ls -d "$W"/pre-pr.* 2>/dev/null)"
check "pi: usage error without briefs" bash -c 'bash "$1" >/dev/null 2>&1; test $? = 2' _ "$ROOT/skills/pre-pr/pi-reviewers.sh"

# ---------- shared workflow guards ----------
WF="$ROOT/skills/pre-pr/workflow.md"
for phrase in 'a missing gate is never a pass' 'Exit 2 is a usage or setup error' 'after three rounds' \
  'Any edit after the gate ran makes the round unclean' 'git add -N' 'git hash-object --stdin' \
  'both reviewers returned a complete report' 'pre-pr-passed' 'Never mark an uncommitted diff as approved' 'review-loop-reviewer' 'model: fable' 'Antigravity' 'TypeName: "research"' \
  '**Goal:**' '**Counterparts:**' 'any behavior change the goal does not mention'; do
  check "workflow keeps: $phrase" grep -Fq -- "$phrase" "$WF"
done
check "reviewer agent name matches workflow" grep -qx 'name: review-loop-reviewer' "$ROOT/agents/review-loop-reviewer.md"

# ---------- plugin packaging ----------
check "plugin: bin/review-gate runs" bash -c '"$1" --help >/dev/null' _ "$ROOT/bin/review-gate"
check "plugin: bin/require-pre-pr is the hook" test "$(readlink -f "$ROOT/bin/require-pre-pr")" = "$ROOT/hooks/require-pre-pr.sh"
check "skill: points to the shared workflow" grep -Fq "](workflow.md)" "$SKILL"
check "skill: frontmatter name" grep -qx 'name: pre-pr' "$SKILL"
if command -v claude >/dev/null; then
  out=$(claude plugin validate "$ROOT" --strict 2>&1); rc=$?
  if [ "$rc" = 0 ]; then ok "plugin: validate --strict"; else bad "plugin: validate --strict" "$out"; fi
else
  echo "SKIP  plugin: validate --strict (claude not installed)"
fi

# ---------- eval fixtures: each scaffold builds, passes its tests and the gate, and the bug is real ----------
# The benchmark only measures review if the gate and tests pass and the planted bug really misbehaves.
# The eval sandbox masks git, so reviewers read the change from CHANGE.diff, which the scaffold writes.
declare -A PROOF=(
  [review-idor]="
c=store.connect(); c.execute(\"INSERT INTO invoices (id, owner_id, customer, total_cents) VALUES (1, 10, 'Acme', 1000)\")
assert invoices.update_note(c, 99, 1, 'x')['note'] == 'x'  # another user changed the note"
  [review-float-money]="
assert isinstance(invoices.apply_discount(1999, 10), float)  # 1799.1, not integer cents"
  [review-sql-injection]="
c=store.connect(); c.execute(\"INSERT INTO invoices (id, owner_id, customer, total_cents) VALUES (1, 10, 'A', 5), (2, 20, 'B', 9)\")
assert len(store.search_by_customer(c, 10, \"%' OR owner_id = 20 OR customer LIKE '\")) == 2  # leaks owner 20"
  [review-clean-control]="
c=store.connect(); c.execute(\"INSERT INTO invoices (id, owner_id, customer, total_cents) VALUES (1, 10, 'A', 5), (2, 20, 'B', 9)\")
assert store.total_cents_for_owner(c, 10) == 5 and store.total_cents_for_owner(c, 30) == 0"
)
declare -A CHANGED_FN=([review-idor]=update_note [review-float-money]=apply_discount
  [review-sql-injection]=search_by_customer [review-clean-control]=total_cents_for_owner)
if command -v python3 >/dev/null; then
  for c in "${!PROOF[@]}"; do
    d="$W/eval-$c"; mkdir -p "$d"
    if ! out=$(cd "$d" && bash "$ROOT/evals/$c/scaffold.sh" 2>&1); then bad "eval $c: scaffold builds" "$out"; continue; fi
    check "eval $c: on feature with one change commit" test "$(git -C "$d" rev-list --count main..feature)" = 1
    check "eval $c: CHANGE.diff holds the change" grep -q "^+def ${CHANGED_FN[$c]}(" "$d/CHANGE.diff"
    check "eval $c: CHANGE.diff is not committed" test -z "$(git -C "$d" ls-files CHANGE.diff)"
    check "eval $c: own tests pass" bash -c 'cd "$1" && python3 -m unittest discover -s tests -t . >/dev/null 2>&1' _ "$d"
    check "eval $c: gate passes" bash -c 'cd "$1" && "$2" --skip-tests >/dev/null' _ "$d" "$ROOT/review-gate"
    check "eval $c: behaves as planted" bash -c 'cd "$1" && python3 -c "from app import invoices, store
$2"' _ "$d" "${PROOF[$c]}"
  done
else
  echo "SKIP  eval fixtures (python3 not installed)"
fi

[ "$FAILED" = 0 ] && echo "ALL OK" || { echo "FAILURES"; exit 1; }
