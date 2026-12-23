#!/usr/bin/env bash
# Claude Code and Codex never ask for permission (Ross, 23 December 2026: "I really don't want it to
# ever ask me for permissions"): nobody sits at these machines to answer. Every command runs at once,
# with the rights of the user it runs as. Pi has no such questions.
#
#   Claude Code  ~/.claude/settings.json: bypassPermissions, its warning counted as read, and what
#                would still wait for a yes is refused, so that the chat goes on (see /permissions).
#                Code Mode is switched on (env.CLAUDE_CODE_EXPERIMENTAL_CODE_MODE; another value stays)
#                ~/.claude.json: his own folders count as trusted, with all in them: ~/dev and the
#                projects of an office (~/office-*/floors). "Anything inside the dev folder on any of
#                these machines is yes, trusted" (Ross, 23 December 2026). Else a new session, also the
#                office's TODO agent, stands at "Do you trust this folder?" until someone presses a key.
#                Run it again when an office is new here. Other folders are still asked about.
#   Codex        ~/.codex/config.toml: approval_policy never, sandbox danger-full-access
#
# Only these keys are written, everything else in the files stays. The first time a file is changed,
# a copy stays beside it with .before-never-ask at the end. Run it as often as you like.
# --check writes nothing, and exits 1 where something is not as it would write it.
#   https://code.claude.com/docs/en/permission-modes#skip-all-checks-with-bypasspermissions-mode
set -euo pipefail
python3 - "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json" "${CODEX_HOME:-$HOME/.codex}/config.toml" "${1:-}" \
    "${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json" <<'PY'
import glob, json, os, re, shutil, sys, tempfile, time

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

trust = sys.argv[4]
home = os.path.expanduser('~')
folders = [f'{home}/dev'] + sorted(glob.glob(f'{home}/office-*/floors'))
lock = os.path.realpath(trust) + '.lock'             # Claude Code's own lock on this file: running sessions write it too
held = False
try:
    if not check and os.path.exists(trust):
        for left in range(200, -1, -1):
            try:
                os.mkdir(lock)
                held = True
                break
            except FileExistsError:
                if not left:
                    raise ValueError('Claude Code is using it, run this again')
                time.sleep(0.05)
    data = json.loads(read(trust) or '{}')
    if not isinstance(data, dict) or not isinstance(data.get('projects', {}), dict):
        raise ValueError('not the shape Claude Code writes')
    new = [f for f in folders if (data.get('projects', {}).get(f) or {}).get('hasTrustDialogAccepted') is not True]
    for folder in new:
        projects = data.setdefault('projects', {})
        projects[folder] = {**(projects.get(folder) or {}), 'hasTrustDialogAccepted': True}
    if new:
        write(trust, json.dumps(data, indent=2, ensure_ascii=False) + '\n')
        check or print('Claude Code trusts ' + ', '.join(new) + ' (new sessions).')
except ValueError as error:
    failed = True
    print(f'{trust} was left alone: {error}', file=sys.stderr)
finally:
    if held:
        os.rmdir(lock)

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
