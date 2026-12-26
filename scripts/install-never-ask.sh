#!/usr/bin/env bash
# Claude Code and Codex never ask for permission (Ross, 23 December 2026: "I really don't want it to
# ever ask me for permissions"): nobody sits at these machines to answer. Every command runs at once,
# with the rights of the user it runs as. Pi has no such questions.
#
#   Claude Code  ~/.claude/settings.json: bypassPermissions, its warning counted as read, and what
#                would still wait for a yes is refused, so that the chat goes on (see /permissions).
#                Code Mode is off (env.CLAUDE_CODE_EXPERIMENTAL_CODE_MODE is 0, which wins over a 1 elsewhere),
#                and on where ~/.config/mint-dev-config/code-mode exists: a machine that only writes code.
#                There the first session waits at a question, in an office unseen: README, "Agents never ask".
#                It has to stand here: an office takes the variable out of the environment of its agents
#                ~/.claude.json: his own folders count as trusted (dotfiles/local-bin/trust-own-folders
#                says which and why); trust-folders.timer does it for new repositories
#   Codex        ~/.codex/config.toml: approval_policy never, sandbox danger-full-access
#
# Only these keys are written, everything else in both files stays. The first time a file is changed,
# a copy stays beside it with .before-never-ask at the end. Run it as often as you like.
# --check writes nothing, and exits 1 where something is not as it would write it.
#   https://code.claude.com/docs/en/permission-modes#skip-all-checks-with-bypasspermissions-mode
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
trouble=0
"$ROOT/dotfiles/local-bin/trust-own-folders" ${1:+"$1"} || trouble=1
if [[ ${1:-} != --check ]]; then
    units="$HOME/.config/systemd/user"
    mkdir -p "$HOME/.local/bin"
    ln -sfn "$ROOT/dotfiles/local-bin/trust-own-folders" "$HOME/.local/bin/trust-own-folders"
    install -D -m 0644 "$ROOT/dotfiles/systemd/trust-folders.service" "$units/trust-folders.service"
    install -D -m 0644 "$ROOT/dotfiles/systemd/trust-folders.timer" "$units/trust-folders.timer"
    systemctl --user daemon-reload && systemctl --user enable --now trust-folders.timer 2>/dev/null ||
        printf 'New repositories are not looked for by themselves: no systemd user session (run this again in one).\n' >&2
fi
python3 - "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json" "${CODEX_HOME:-$HOME/.codex}/config.toml" "${1:-}" <<'PY' || trouble=1
import json, os, re, shutil, sys, tempfile

def read(path):
    return open(path, encoding='utf-8').read() if os.path.exists(path) else ''

differs = []

def write(path, text):
    if check:
        differs.append(path)
        print(f'{path} is not as it should be.')
        return
    real = os.path.realpath(path)
    os.makedirs(os.path.dirname(real), exist_ok=True)
    if os.path.exists(real) and not os.path.exists(path + '.before-never-ask'):
        shutil.copy2(real, path + '.before-never-ask')
    fd, part = tempfile.mkstemp(dir=os.path.dirname(real))
    with os.fdopen(fd, 'w', encoding='utf-8') as out:
        out.write(text)
    if os.path.exists(real):
        os.chmod(part, os.stat(real).st_mode & 0o777)
    os.replace(part, real)

claude, codex = sys.argv[1:3]
check = sys.argv[3] == '--check'
failed = False
try:
    data = json.loads(read(claude) or '{}')
    if not isinstance(data, dict) or not all(isinstance(data.get(k, {}), dict) for k in ('permissions', 'env')):
        raise ValueError('not the shape Claude Code writes')
    before = json.dumps(data)
    data.setdefault('permissions', {}).update(defaultMode='bypassPermissions', denyInsteadOfPrompting=True)
    data['skipDangerousModePermissionPrompt'] = True
    code_mode = os.path.exists(os.path.expanduser('~/.config/mint-dev-config/code-mode'))
    data.setdefault('env', {})['CLAUDE_CODE_EXPERIMENTAL_CODE_MODE'] = '1' if code_mode else '0'
    if json.dumps(data) != before:
        write(claude, json.dumps(data, indent=2, ensure_ascii=False) + '\n')
        check or print('Claude Code never asks for permission (new sessions).')
except ValueError as error:
    failed = True
    print(f'{claude} was left alone, it cannot be read: {error}', file=sys.stderr)

old = read(codex)
table = re.search(r'(?m)^\s*\[', old)               # keys before the first [table] belong to no table
top, rest = (old[:table.start()], old[table.start():]) if table else (old, '')
for key, value in (('sandbox_mode', 'danger-full-access'), ('approval_policy', 'never')):
    line = f'{key} = "{value}"'
    if not re.search(rf'(?m)^{re.escape(line)}\s*$', top):
        top = line + '\n' + re.sub(rf'(?m)^\s*{key}\s*=.*\n?', '', top)
if top + rest != old:
    write(codex, top + rest)
    check or print('Codex never asks for permission (new sessions).')
sys.exit(failed or bool(differs))
PY
exit "$trouble"
