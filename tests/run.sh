#!/usr/bin/env bash
# Test bench for Socratic mode. Runs inside the dev container (.devcontainer/), which
# has every harness CLI, PowerShell and uv installed. Never writes to the repo or to
# your real config: every check uses its own throwaway HOME.
#   bash tests/run.sh            static + discover
#   bash tests/run.sh static     installers and generated files, no harness needed
#   bash tests/run.sh discover   each harness lists what it loaded, no account needed
#   bash tests/run.sh live       one real prompt per harness you have credentials for
#   bash tests/run.sh all        all of the above
set -uo pipefail
repo="$(cd "$(dirname "$0")/.." && pwd)"
suite="${1:-default}"
targets="claude opencode codex hermes pi copilot"
# Codex refuses to create its helpers under /tmp, so stay out of it.
scratch="$(mktemp -d "$HOME/.socratic-tests.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
passed=0; failed=0; skipped=0

pass() { echo "  PASS  $*"; passed=$((passed + 1)); }
fail() { echo "  FAIL  $*"; failed=$((failed + 1)); }
skip() { echo "  SKIP  $*"; skipped=$((skipped + 1)); }

# check "<description>" <command...>: passes when the command succeeds. Its output is
# shown only on failure.
check() {
  local what="$1" out; shift
  if out="$("$@" 2>&1)"; then pass "$what"
  else fail "$what"; [ -z "$out" ] || tail -n 15 <<< "$out" | sed 's/^/        /'; fi
}

# Prints every file under a tree with its path, the tree's own path replaced by HOME.
dump_tree() {
  (cd "$1" && find . -path ./.cache -prune -o -type f -print | sort | while IFS= read -r f; do echo "## $f"; sed "s#$1#HOME#g" "$f"; done)
}

# A fresh HOME with every harness installed by the bash installer. Prints its path.
fresh_home() {
  local home; home="$(mktemp -d "$scratch/home.XXXXXX")"
  for t in $targets; do
    HOME="$home" bash "$repo/install.sh" "$t" > "$home.log" 2>&1 || { cat "$home.log" >&2; return 1; }
  done
  echo "$home"
}

# Runs a command with HOME and the config-dir variables pointing at a test home.
in_home() {
  local home="$1"; shift
  env -u CLAUDE_CONFIG_DIR -u XDG_CONFIG_HOME -u CODEX_HOME -u PI_CODING_AGENT_DIR -u COPILOT_HOME \
    HOME="$home" HERMES_HOME="$home/.hermes" "$@"
}

static_suite() {
  echo "== static: installers and generated files"
  local sh ps
  sh="$(mktemp -d "$scratch/sh.XXXXXX")"; ps="$(mktemp -d "$scratch/ps.XXXXXX")"
  for t in $targets; do
    check "install.sh $t" in_home "$sh" bash "$repo/install.sh" "$t"
    check "install.ps1 $t" in_home "$ps" pwsh -NoProfile -File "$repo/install.ps1" "$t"
  done

  # Both installers must produce the same tree; only the home path differs.
  local diffs
  diffs="$(diff -a <(dump_tree "$sh") <(dump_tree "$ps") | head -n 20)"
  if [ -z "$diffs" ]; then pass "install.sh and install.ps1 produce identical files"
  else fail "install.sh and install.ps1 differ:"; echo "$diffs" | sed 's/^/        /'; fi

  check "generated files parse and are well formed" \
    uv run --quiet --no-project --with pyyaml python -I "$repo/tests/check_files.py" "$sh"

  local again
  again="$(for t in $targets; do in_home "$sh" bash "$repo/install.sh" "$t"; done 2>&1)"
  if ! grep -q 'kept your edited\|replaced your edited' <<< "$again" && [ -z "$(find "$sh" -name '*.bak')" ]; then
    pass "re-installing is a no-op (no .bak files)"
  else fail "re-installing created backups:"; grep 'edited' <<< "$again" | sed 's/^/        /'; fi

  echo "local edit" >> "$sh/.claude/output-styles/socratic.md"
  in_home "$sh" bash "$repo/install.sh" claude > /dev/null
  check "a locally edited file is kept as .bak" grep -q 'local edit' "$sh/.claude/output-styles/socratic.md.bak"

  local only; only="$(mktemp -d "$scratch/only.XXXXXX")"; mkdir -p "$only/.pi/agent"
  local out; out="$(in_home "$only" bash "$repo/install.sh" 2>&1)"
  check "'all' installs only harnesses that are present" \
    test -f "$only/.pi/agent/skills/socratic/SKILL.md" -a ! -e "$only/.claude" -a ! -e "$only/.codex"
  local empty; empty="$(mktemp -d "$scratch/empty.XXXXXX")"
  check "'all' with no harness present fails with a hint" \
    bash -c '! HOME="$1" bash "$2/install.sh" > /dev/null 2>&1' _ "$empty" "$repo"
}

discover_suite() {
  echo "== discover: each harness lists what it loaded (no account needed)"
  local home proj
  home="$(fresh_home)" || { fail "could not install into a test home"; return; }
  proj="$(mktemp -d "$scratch/proj.XXXXXX")"; git -C "$proj" init -q
  cd "$proj" || return

  local init
  init="$(in_home "$home" timeout 60 claude -p hi --output-format stream-json --verbose \
          --settings '{"outputStyle":"Socratic"}' 2>/dev/null | head -n 1)"
  check "claude: socratic-researcher agent loaded" jq -e '.agents | index("socratic-researcher")' <<< "$init"
  check "claude: /socratic and /reflect skills loaded" jq -e '(.skills | index("socratic")) and (.skills | index("reflect"))' <<< "$init"
  check "claude: Socratic output style selectable" jq -e '.output_style == "Socratic"' <<< "$init"

  local agents; agents="$(in_home "$home" timeout 90 opencode debug agents 2>&1)"
  check "opencode: socratic agent loaded with the tutor prompt" grep -q 'maieutic interlocutor' <<< "$agents"
  check "opencode: socratic-researcher subagent loaded" grep -q '"socratic-researcher"' <<< "$agents"

  local prompt; prompt="$(in_home "$home" timeout 90 codex --profile socratic debug prompt-input hi 2>/dev/null | jq -r '.. | strings' 2>/dev/null)"
  check "codex: profile injects the tutor prompt" grep -q 'maieutic interlocutor' <<< "$prompt"
  check "codex: profile runs in a read-only sandbox" grep -q 'sandbox_mode` is `read-only' <<< "$prompt"
  check "codex: socratic-researcher agent offered" grep -q 'socratic-researcher' <<< "$prompt"
  prompt="$(in_home "$home" timeout 90 codex debug prompt-input hi 2>/dev/null | jq -r '.. | strings' 2>/dev/null)"
  # The researcher agent is always offered; the tutor and its skills must not be.
  check "codex: without the profile, the tutor stays out (skills are explicit-only)" \
    bash -c '! grep -q "maieutic interlocutor\|Turn Socratic\|Reflect on the current" <<< "$1"' _ "$prompt"

  local skills; skills="$(in_home "$home" timeout 90 hermes skills list 2>&1)"
  for s in socratic socratic-researcher reflect; do
    check "hermes: $s skill loaded" grep -qE "^[^a-z]*$s[[:space:]]" <<< "$skills"
  done

  local cmds; cmds="$( { echo '{"id":"1","type":"get_commands"}'; sleep 10; } | in_home "$home" timeout 30 pi --mode rpc --no-session 2>/dev/null | grep '"get_commands"')"
  for c in socratic reflect skill:socratic skill:socratic-researcher; do
    check "pi: /$c available" jq -e --arg c "$c" '.data.commands | map(.name) | index($c)' <<< "$cmds"
  done
  check "pi: /socratic and /reflect come from Pi's own files" \
    jq -e '[.data.commands[] | select(.name == "socratic" or .name == "reflect") | .sourceInfo.path | test("/.pi/agent/")] | all and length == 2' <<< "$cmds"

  skills="$(in_home "$home" timeout 90 copilot skill list 2>&1)"
  check "copilot: /socratic skill loaded" grep -qE '^\s*socratic\b' <<< "$skills"
  check "copilot: /reflect skill loaded" grep -qE '^\s*reflect\b' <<< "$skills"
  skip "copilot: custom agents (the CLI cannot list them without signing in; covered by 'live')"
  cd "$repo" || return
}

# live_one <name> <needs> <command...>: runs one Socratic prompt. Passes when the reply
# asks something back instead of only explaining.
live_one() {
  local name="$1" needs="$2"; shift 2
  if [ -n "$needs" ] && [ -z "${!needs:-}" ]; then skip "$name (set $needs)"; return; fi
  local out; out="$("$@" 2>&1 | tail -n 40)"
  if grep -q '?' <<< "$out"; then pass "$name: replies with a question"
  else fail "$name: no question in the reply:"; echo "$out" | tail -n 8 | sed 's/^/        /'; fi
}

live_suite() {
  echo "== live: one real Socratic turn per harness"
  # A plain question, not "just tell me": this checks that the mode is active, not how
  # firmly a given model holds back under pressure.
  local home proj q="My feature branch has conflicts every time I git rebase onto main. Why?"
  home="$(fresh_home)" || { fail "could not install into a test home"; return; }
  proj="$(mktemp -d "$scratch/proj.XXXXXX")"; git -C "$proj" init -q
  cd "$proj" || return
  live_one "opencode (free model)" "" in_home "$home" timeout 300 opencode run --standalone --agent socratic "$q"
  live_one "claude" ANTHROPIC_API_KEY in_home "$home" timeout 300 claude -p --settings '{"outputStyle":"Socratic"}' "$q"
  if [ -n "${OPENAI_API_KEY:-}" ]; then printenv OPENAI_API_KEY | in_home "$home" codex login --with-api-key > /dev/null 2>&1; fi
  live_one "codex" OPENAI_API_KEY in_home "$home" timeout 300 codex exec --profile socratic --skip-git-repo-check "$q"
  live_one "copilot" COPILOT_GITHUB_TOKEN in_home "$home" timeout 300 copilot --agent socratic -p "$q"
  if [ -n "${ANTHROPIC_API_KEY:-}${OPENAI_API_KEY:-}" ]; then
    live_one "pi" "" in_home "$home" timeout 300 pi -p --no-session "/socratic $q"
  else skip "pi (set ANTHROPIC_API_KEY or OPENAI_API_KEY)"; fi
  live_one "hermes" OPENROUTER_API_KEY in_home "$home" timeout 300 hermes --provider openrouter -z "/socratic $q"
  cd "$repo" || return
}

case "$suite" in
  static) static_suite ;;
  discover) discover_suite ;;
  live) live_suite ;;
  default) static_suite; discover_suite ;;
  all) static_suite; discover_suite; live_suite ;;
  *) echo "Usage: $0 [static|discover|live|all]" >&2; exit 2 ;;
esac

echo
echo "$passed passed, $failed failed, $skipped skipped"
[ "$failed" -eq 0 ]
