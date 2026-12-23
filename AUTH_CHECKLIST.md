# Per-machine setup checklist

**Guided version:** sign in to Claude Code (`claude auth login`), run `claude`, and type `/setup-machine`. It walks through every sign-in one step at a time; say done or skip.

**A new laptop with an Agent Office** needs only the steps in the README, [A new machine with an Agent Office](README.md#a-new-machine-with-an-agent-office). From a computer that is set up already, `new-machine` does the Tailscale, GitHub, Claude, Codex and Pi sign-ins below, each on a page that opens there. Otherwise `agent-office setup` asks for GitHub and Tailscale itself. The rest of this list can wait.

The bootstrap records software and portable preferences, not application login state. Bash can load private environment values from `~/.config/mint-dev-config/private.env`, outside the repository. Keep that file mode `0600`; never reproduce its values in logs or documentation.

## Remote access prerequisite

- [ ] Install Linux Mint 22.3 or 27, x86-64, normally; leave Cinnamon installed.
- [ ] Install Tailscale on the fresh machine and join the Tailnet with `sudo tailscale up`. Once this repository is there, `./scripts/install-tailscale.sh` (`agent-office tailscale` on a machine with an office) makes it last: start at boot, the machine's name, SSH, no sudo.
- [ ] Switch off the machine's key expiry at https://login.tailscale.com/admin/machines (its menu, **Disable key expiry**). An expired key cuts it off after some months.
- [ ] Establish SSH access: either install/enable OpenSSH server and authorize the approved public key, or enable Tailscale SSH with `sudo tailscale set --ssh` and configure the Tailnet SSH access policy. Do not copy private keys.
- [ ] Verify the remote login and sudo access before attempting bootstrap. Keep an existing access path open while changing network or session settings.

## Tool and project authentication

- [ ] Sign in to GitHub CLI with `gh auth login --insecure-storage` on a machine with an office (kept in a file only you can read, so that the office has it before anybody logs in), else `gh auth login`; verify with `gh auth status`.
- [ ] Set Git identity: `git config --global user.name "Ross Plunkett"` and `git config --global user.email "YOUR_EMAIL"`.
- [ ] Authenticate Railway with `railway login`.
- [ ] The first `claude` on a machine asks whether to turn on Code Mode, which the settings switch on. Choose **Yes, turn on Code Mode**: **No** is preselected. It is asked once, at a terminal, so answer it before you leave the computer to agents.
- [ ] Only for OpenRouter models: run `pi` and type `/login openrouter` (kept in `~/.pi/agent/auth.json`). A key that is only in `~/.config/mint-dev-config/private.env` reaches your own shells, not an office that starts with the computer.
- [ ] Run Claude Code, Codex, OMP, and Pi and complete their appropriate provider/account setup. Do not copy agent auth/session databases from another workstation.
- [ ] For the [Pi profile](pi/README.md), authenticate Claude Code's subscription separately from Pi's OpenAI `/login`; verify the bridge plan matches the account. Launch subscription-backed Pi without exported Anthropic API/gateway variables. Select an available model if the recorded startup ID is unavailable.
- [ ] Verify Pi's title/widget/theme/flair and explicitly requested foreground/async Claude children in `/subagents-fleet`. Review automatic project trust and subagent authority choices before using untrusted checkouts.
- [ ] Complete OpenCode and CodeRabbit authentication for their intended use.
- [ ] Open Android Studio (bootstrap installs it on a computer with a screen), install required SDK/platform tools, accept licenses, and restore signing keys only from an approved private backup.
- [ ] If private project checkouts were deferred, rerun `./bootstrap.sh --with-projects` after GitHub login.

## Desktop and runtime acceptance

- [ ] Log out or reboot after Docker group changes; verify `docker run --rm hello-world`.
- [ ] Select **i3** at login; leave Cinnamon available as a fallback. On Mint 27 don't choose **Cinnamon (Wayland)**: the number pad and dictation need X11.
- [ ] Confirm GNOME Terminal's black background, blue text, Ubuntu Mono 12, 7% transparency, hidden scrollbar/bell, and hidden menubar.
- [ ] Test workspace, audio, screenshot behavior, and that the screen stays lit and unlocked when idle. **Super+Shift+X force-kills applications.** Super+Q and the karaoke launcher are intentionally absent.
- [ ] Check CopyQ pin/tag commands; do not restore old clipboard history.
- [ ] Launch Blender and draw.io. Add any required Blender add-ons separately; no scene, add-on credential, or application session state is copied automatically.
- [ ] Test **Super+D → o → Enter** after the Ross-o-Fone checkout and OMP authentication are ready.
- [ ] Run `~/mint-dev-config/doctor.sh` from an interactive terminal and resolve every `MISS` or `OLD` result.

Never add new tokens, `.env` files, SSH/private keys, Android keystores, Tailscale state, or application credential databases to this repository.
