---
name: setup-machine
description: Walk the user through signing in to everything on a new machine, one step at a time. Only when the user types /setup-machine.
disable-model-invocation: true
---

# Set up this machine

The user is at this machine (Linux Mint 22.3 or 27; the steps are the same) and does each step themselves. You only guide.

- Show **one** step, then stop and wait.
- When they say it's done, show the next. When they say skip, move on.
- Don't check, detect or run anything to confirm a step. Take their word.
- If they're stuck, help with that step before going on.
- Give commands to run in their own terminal (sign-ins need a real one and a browser).
- At the end, list what was skipped. They can rerun `/setup-machine` any time and say where to start.

Before step 1, show the list of step titles so they can skip ahead.

## Steps

1. **Google account 1 in Chrome.** Open Chrome, click the profile icon top right, sign in with the first Google account and turn on sync.
2. **Google account 2 in Chrome.** Profile icon, **Add Chrome profile**, sign in with the second account. A separate profile keeps the two apart.
3. **Tailscale.** In the mint-dev-config checkout, `./scripts/install-tailscale.sh` (`agent-office tailscale` where this machine has an Agent Office), then open the link it prints and sign in with the account the other machines use. Then https://login.tailscale.com/admin/machines: find this machine, open its menu, **Disable key expiry**.
4. **Claude Code.** `claude auth login`. Already done if you are Claude reading this: say so and go on.
5. **Codex.** `codex login`, choose the ChatGPT sign-in.
6. **OpenAI in Pi.** Run `pi`, type `/login`, choose OpenAI (ChatGPT).
7. **OpenAI in OMP.** `omp login openai-codex`. OMP uses OpenAI only for now; don't give it an Anthropic sign-in or key.
8. **GitHub.** `gh auth login`, then `gh auth setup-git`. Then `./bootstrap.sh --with-projects` in the mint-dev-config checkout if the private repos were skipped.
9. **Railway.** `railway login`.
10. **OpenCode.** `opencode auth login`.
11. **CodeRabbit.** `coderabbit auth login`.
12. **Reboot**, so the Docker and audio groups and kernel options apply. At the login screen, **Log Out** fully before picking bspwm or i3: switching user returns to the running session. On Mint 27, don't pick Cinnamon (Wayland): the number pad and dictation need X11.
