#!/usr/bin/env bash
# Failure paths of dotfiles/local-bin/agent-office, in scratch directories: it never signals an office
# it did not start from its own install clone, so a running office is never touched here.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
prog="$ROOT/dotfiles/local-bin/agent-office"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
fail() { printf 'not ok - %s\n' "$1" >&2; exit 1; }
pass() { printf 'ok - %s\n' "$1"; }

out=$(AGENT_OFFICE_INSTALL_DIR="$work/none" "$prog" stop)
[[ "$out" == 'not running' ]] || fail "stop with nothing installed says: $out"
pass 'stop with nothing installed reports not running'

if AGENT_OFFICE_INSTALL_DIR="$work/none" "$prog" start 2>/dev/null; then fail 'start of an unbuilt install succeeded'; fi
pass 'start refuses an install that is not built'

if AGENT_OFFICE_INSTALL_DIR="$HOME/dev/new-agent-office" "$prog" status 2>/dev/null; then fail 'the development checkout was accepted as an office'; fi
pass 'the development checkout is never run as an office'

if AGENT_OFFICE_MACHINE=nowhere AGENT_OFFICE_INSTALL_DIR="$work/none" "$prog" status 2>/dev/null; then fail 'unknown machine accepted'; fi
pass 'unknown machine without a profile stops'

"$prog" help | grep -q 'stop | exit | quit' || fail 'help lists the stop aliases'
pass 'help lists run/start and exit/quit aliases'

grep -q 'env "${EXTRA_ENV\[@\]}" AGENT_OFFICE_INSTALLED=1 ' "$prog" || fail 'start marks the office as installed'
pass 'start marks the office as installed, so it records its home for office-tasks'
