#!/usr/bin/env bash
# Claude Code never stops a chat to ask for permission (Ross, 23 December 2026): it runs in auto
# mode, and what would wait for a yes is refused instead. The chat goes on, and the refused call
# waits under /permissions, "Recently blocked", where a person can allow it.
#
# Writes only these keys into ~/.claude/settings.json and keeps everything else in it. A person who
# has set one of them otherwise keeps their choice, unless --force is given. Run it as often as you like.
#   https://code.claude.com/docs/en/settings-reference#permissions-denyinsteadofprompting
set -euo pipefail
file="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json"
mkdir -p "$(dirname "$file")"
python3 - "$file" "${1:-}" <<'PY'
import json, os, sys, tempfile
path, force = sys.argv[1], sys.argv[2] == '--force'
want = {'defaultMode': 'auto', 'denyInsteadOfPrompting': True}
text = open(path, encoding='utf-8').read() if os.path.exists(path) else ''
try:
    data = json.loads(text) if text.strip() else {}
    if not isinstance(data, dict) or not isinstance(data.get('permissions', {}), dict):
        raise ValueError('not the shape Claude Code writes')
except ValueError as error:
    sys.exit(f'{path} was left alone, it cannot be read: {error}')
have = data.setdefault('permissions', {})
new = {key: value for key, value in want.items() if (force or key not in have) and have.get(key) != value}
kept = [key for key, value in want.items() if key not in new and have.get(key) != value]
if kept:
    print('Kept your own choice for: ' + ', '.join(kept) + ' (--force changes it)')
if not new:
    sys.exit(0)
have.update(new)
real = os.path.realpath(path)
fd, part = tempfile.mkstemp(dir=os.path.dirname(real))
with os.fdopen(fd, 'w', encoding='utf-8') as out:
    json.dump(data, out, indent=2, ensure_ascii=False)
    out.write('\n')
if os.path.exists(real):
    os.chmod(part, os.stat(real).st_mode & 0o777)
os.replace(part, real)
print('Claude Code: a permission question no longer stops a chat (new sessions).')
PY
