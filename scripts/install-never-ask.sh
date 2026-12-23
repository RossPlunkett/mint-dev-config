#!/usr/bin/env bash
# Claude Code and Codex never ask for permission (Ross, 23 December 2026: "I really don't want it to
# ever ask me for permissions"): nobody sits at these machines to answer. Every command runs at once,
# with the rights of the user it runs as. Pi has no such questions.
#
#   Claude Code  ~/.claude/settings.json: bypassPermissions, its warning counted as read, and what
#                would still wait for a yes is refused, so that the chat goes on (see /permissions).
#                Code Mode is switched on (env.CLAUDE_CODE_EXPERIMENTAL_CODE_MODE; another value stays)
#   Codex        ~/.codex/config.toml: approval_policy never, sandbox danger-full-access
#
# Only these keys are written, everything else in both files stays. The first time a file is changed,
# a copy stays beside it with .before-never-ask at the end. Run it as often as you like.
# --check writes nothing, and exits 1 where something is not as it would write it.
#   https://code.claude.com/docs/en/permission-modes#skip-all-checks-with-bypasspermissions-mode
set -euo pipefail
python3 - "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json" "${CODEX_HOME:-$HOME/.codex}/config.toml" "${1:-}" <<'PY'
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
    data.setdefault('env', {}).setdefault('CLAUDE_CODE_EXPERIMENTAL_CODE_MODE', '1')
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
