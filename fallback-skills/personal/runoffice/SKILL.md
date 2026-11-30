---
name: runoffice
description: Open the Agent Office on this laptop - Railway SSH tunnel plus a fullscreen Chrome incognito window on a desktop/workspace of the running window manager. Use for /runoffice or "open the office".
disable-model-invocation: true
---

Run `office-open <desktop>` (installed by mint-dev-config into `~/.local/bin`).

- Desktop named in the request (e.g. "workspace 2"): pass it, `office-open 2`. It is created on the focused monitor if absent.
- None named: `office-open next`, the first empty desktop on the focused monitor (the one the request came from), or a new numbered desktop there if all are taken.

It detects the window manager (`wmctrl -m`, then the running process; if neither names one, bspwm, then i3, whichever answers; `OFFICE_WM=bspwm|i3` forces one), so "open office on 5" means desktop 5 under bspwm and workspace 5 under i3. It reuses a live tunnel on `localhost:4600`, otherwise starts `~/dev/new-agent-office/scripts/startOffice.sh --no-open` in the background (log `$XDG_RUNTIME_DIR/office-tunnel.log`), then opens the incognito window, moves it to the desktop and fullscreens it. It prints `office: <wm> desktop|workspace N, window ID, URL`.

Report the desktop and that the tunnel stays up after the window closes; stop it with `pkill -f "railway.sh open --name oaken-delta"`. If it reports no bspwm or i3 found, say so rather than guessing a workspace.
