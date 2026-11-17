---
name: runoffice
description: Open the Agent Office on this laptop - Railway SSH tunnel plus a fullscreen Chrome incognito window on a bspwm desktop. Use for /runoffice or "open the office".
disable-model-invocation: true
---

Run `office-open <desktop>` (installed by mint-dev-config into `~/.local/bin`).

- Desktop named in the request (e.g. "workspace 2"): pass it, `office-open 2`. It is created on the focused monitor if absent.
- None named: `office-open next`, the first empty desktop on the focused monitor (the one the request came from), or a new numbered desktop there if all are taken.

It reuses a live tunnel on `localhost:4600`, otherwise starts `~/dev/new-agent-office/scripts/startOffice.sh --no-open` in the background (log `$XDG_RUNTIME_DIR/office-tunnel.log`), then opens the incognito window, moves it to the desktop and fullscreens it. It prints `office: desktop N, window ID, URL`.

Report the desktop and that the tunnel stays up after the window closes; stop it with `pkill -f "railway.sh open --name oaken-delta"`. bspwm only: if `bspc query -M` fails, say so rather than guessing a workspace.
