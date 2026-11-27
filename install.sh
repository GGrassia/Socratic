#!/usr/bin/env bash
# Installs Socratic mode globally (user-level, not per project) on macOS and Linux.
#   ./install.sh            every harness whose config dir already exists
#   ./install.sh claude     Claude Code only  -> $CLAUDE_CONFIG_DIR or ~/.claude
#   ./install.sh opencode   OpenCode only     -> $XDG_CONFIG_HOME/opencode or ~/.config/opencode
#   ./install.sh codex      Codex only        -> $CODEX_HOME or ~/.codex, skills in ~/.agents/skills
#   ./install.sh hermes     Hermes only       -> $HERMES_HOME or ~/.hermes
#   ./install.sh pi         Pi only           -> $PI_CODING_AGENT_DIR or ~/.pi/agent
#   ./install.sh copilot    GitHub Copilot    -> $COPILOT_HOME or ~/.copilot, Visual Studio agent in ~/.github/agents
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
target="${1:-all}"
harnesses="claude opencode codex hermes pi copilot"

case "$target" in
  all|claude|opencode|codex|hermes|pi|copilot) ;;
  *) echo "Usage: $0 [all|claude|opencode|codex|hermes|pi|copilot]" >&2; exit 1 ;;
esac

stage=""
trap '[ -z "$stage" ] || rm -rf "$stage"' EXIT

die() { echo "" >&2; for line in "$@"; do echo "$line" >&2; done; exit 1; }

copy_tree() {
  [ -d "$1" ] || die "Missing source folder: $1"
  mkdir -p "$2"
  ( cd "$1" && find . -type f ) | while IFS= read -r rel; do
    rel="${rel#./}"
    src="$1/$rel"; dst="$2/$rel"
    mkdir -p "$(dirname "$dst")"
    # Keep whatever the person customised before we overwrite it. Never overwrite an
    # older backup: a second edit would otherwise destroy the first one. Line endings
    # alone don't count as an edit.
    if [ -f "$dst" ] && ! cmp -s <(tr -d '\r' < "$src") <(tr -d '\r' < "$dst"); then
      if [ -f "$dst.bak" ]; then
        echo "  replaced your edited $rel; older copy still in $rel.bak"
      else
        cp "$dst" "$dst.bak"
        echo "  kept your edited $rel as $rel.bak"
      fi
    fi
    cp "$src" "$dst"
  done
}

# Prints a source file with LF endings and without a BOM.
clean() {
  awk '{ sub(/\r$/, "") } NR == 1 { sub(/^\357\273\277/, "") } { print }' "$1"
}

# Replaces {{config_dir}} with the harness config dir on stdin.
fill() {
  CONFIG_DIR="$1" awk '
    BEGIN { t = "{{config_dir}}"; v = ENVIRON["CONFIG_DIR"] }
    { out = ""; s = $0
      while ((i = index(s, t)) > 0) { out = out substr(s, 1, i - 1) v; s = substr(s, i + length(t)) }
      print out s }'
}

# Every prompt has a single source in shared/. Each harness folder holds a manifest,
# prompts.tsv, that says where each prompt goes and which harness-specific header and
# tail wrap it. Rows have the columns: kind, destination, header, tail.
#   kind         tutor, researcher or reflect (shared/<kind>.md), or file to copy the
#                header verbatim
#   destination  relative to the config dir, or to your home when it starts with ~/
#   header/tail  files in the harness folder; - for none
# A .toml destination is closed with ''' after the tail, so its header must end by
# opening a ''' literal string.
install_harness() {
  dir="$here/harnesses/$1"; cfg="$2"
  [ -f "$dir/prompts.tsv" ] || die "Missing manifest: $dir/prompts.tsv"
  stage="$(mktemp -d)"
  while IFS=$'\t' read -r kind dst header tail || [ -n "$kind" ]; do
    kind="${kind%$'\r'}"; dst="${dst%$'\r'}"; header="${header%$'\r'}"; tail="${tail%$'\r'}"
    case "$kind" in ''|'#'*) continue ;; esac
    [ -n "$dst" ] && [ -f "$dir/$header" ] || die "Bad row in $dir/prompts.tsv: $kind $dst $header $tail"
    case "$dst" in
      '~/'*) out="$stage/home/${dst#\~/}" ;;
      *) out="$stage/config/$dst" ;;
    esac
    mkdir -p "$(dirname "$out")"
    if [ "$kind" = file ]; then
      clean "$dir/$header" | fill "$cfg" > "$out"
      continue
    fi
    body="$here/shared/$kind.md"
    # An empty body would install a mode with no instructions in it.
    grep -q '[^[:space:]]' "$body" 2>/dev/null || die "Missing or empty prompt: $body"
    case "$dst" in
      *.toml) ! grep -q "'''" "$body" || die "$body contains ''', which would end the TOML string in $dst." ;;
    esac
    [ "$tail" = - ] || [ -f "$dir/$tail" ] || die "Missing tail: $dir/$tail"
    {
      clean "$dir/$header"; echo
      clean "$body"
      if [ "$tail" != - ]; then echo; clean "$dir/$tail"; fi
      case "$dst" in *.toml) echo "'''" ;; esac
    } | fill "$cfg" > "$out"
  done < "$dir/prompts.tsv"
  if [ -d "$stage/config" ]; then copy_tree "$stage/config" "$cfg"; fi
  if [ -d "$stage/home" ]; then copy_tree "$stage/home" "$HOME"; fi
  rm -rf "$stage"; stage=""
}

config_dir() {
  case "$1" in
    claude) echo "${CLAUDE_CONFIG_DIR:-$HOME/.claude}" ;;
    opencode) echo "${XDG_CONFIG_HOME:-$HOME/.config}/opencode" ;;
    codex) echo "${CODEX_HOME:-$HOME/.codex}" ;;
    hermes) echo "${HERMES_HOME:-$HOME/.hermes}" ;;
    pi) echo "${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}" ;;
    copilot) echo "${COPILOT_HOME:-$HOME/.copilot}" ;;
  esac
}

installed=0
for h in $harnesses; do
  [ "$target" = all ] || [ "$target" = "$h" ] || continue
  dest="$(config_dir "$h")"
  if [ "$target" = all ] && [ ! -d "$dest" ]; then
    echo "Skipping $h: $dest not found (run '$0 $h' to install anyway)"
    continue
  fi
  case "$h" in
    claude)
      install_harness claude-code "$dest"
      echo "Claude Code: installed in $dest (pick 'Socratic' in /config, or type /socratic)" ;;
    opencode)
      install_harness opencode "$dest"
      echo "OpenCode: installed in $dest (press Tab to switch to 'socratic')"
      if [ -z "${OPENCODE_ENABLE_EXA:-}" ]; then
        echo "  Note: OpenCode's websearch needs OPENCODE_ENABLE_EXA=1 unless you use OpenCode Zen models."
        echo "  To set it permanently, add 'export OPENCODE_ENABLE_EXA=1' to your shell profile."
      fi ;;
    codex)
      install_harness codex "$dest"
      echo "Codex: installed in $dest and ~/.agents/skills (run 'codex --profile socratic', or type \$socratic)" ;;
    hermes)
      install_harness hermes "$dest"
      echo "Hermes: installed in $dest (type /socratic; start a new session if Hermes is already running)" ;;
    pi)
      install_harness pi "$dest"
      echo "Pi: installed in $dest (type /socratic)" ;;
    copilot)
      install_harness copilot "$dest"
      echo "GitHub Copilot: installed in $dest and ~/.github/agents (pick the 'socratic' agent, or type /socratic)" ;;
  esac
  installed=$((installed + 1))
done

if [ "$installed" -eq 0 ]; then
  echo "No harness found. Name one explicitly: $0 [claude|opencode|codex|hermes|pi|copilot]" >&2
  exit 1
fi

mkdir -p "$HOME/socratic-journal"
