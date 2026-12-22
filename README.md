# Mint development workstation

Rebuild this development environment on **Linux Mint 22.3, x86-64**, with **i3 as the daily-driver session**. Keep Cinnamon installed as a fallback: the bootstrap adds i3 without removing Cinnamon or changing the login manager's session selection.

## Install

Start with a normal Mint 22.3 installation and internet access. Install Git, then clone this repository:

```bash
sudo apt-get update
sudo apt-get install -y git
git clone https://github.com/rossplunkett/mint-dev-config.git ~/mint-dev-config
cd ~/mint-dev-config
./bootstrap.sh --dry-run --with-projects
./bootstrap.sh --with-projects
```

`--with-projects` checks out the Ross-o-Fone client, server, Sauce and drift-native under `~/dev/ross-o-fone`. Use `--skip-build` to clone without running project dependency installs, the initial JUCE desktop build or the Wicked Engine build. Private checkouts are deferred until GitHub CLI authentication is ready; finish [AUTH_CHECKLIST.md](AUTH_CHECKLIST.md), then rerun bootstrap.

Existing configuration is backed up under `~/.config-backups` before repository links replace it. Repeat runs are supported. This is an installation recipe, not an uninstaller: excluding a tool does not remove an independently installed copy or its data from an existing machine.

Log out and select **i3** at the login screen. Log out or reboot after Docker group changes. Run `./doctor.sh` from an interactive terminal after setup.

## Recorded software

- i3, GNOME Terminal, dmenu, CopyQ, screen locking, screenshot tools, and portable Bash configuration; Cinnamon remains available.
- APT development tools, JUCE and PipeWire/JACK/ALSA dependencies with [low-latency audio](#low-latency-audio) settings, Wicked Engine build/runtime dependencies (SDL2, Vulkan, lld), Android prerequisites (adb, JDK), **ripgrep owned by APT**, and Docker Engine/CLI, containerd, Buildx, and Compose.
- Tailscale, Chrome and Scrivano (user Flatpak). Android Studio is no longer installed.
- Wicked Engine and its Editor, Release, at drift-native's pinned commit (`native/scripts/wicked-build.sh --editor`, 4 jobs by default; `WICKED_JOBS` overrides) under `~/workspace/wicked-engine`, built with the projects.
- Homebrew Neovim, GitHub CLI, lazygit, gitui, dysk, and LuaRocks. Node and `http-server` are not declared in Homebrew.
- NVM Node 22; npm Claude Code, Railway CLI, `http-server`, Bun, and Pi (`@earendil-works/pi-coding-agent`).
- **OMP and Codex standalone installers**, OpenCode, CodeRabbit, uv, and uv-managed trafilatura.
- **Blender 5.2.2 LTS** from the official Linux x64 archive, installed outside Downloads, with Blender MCP from the pinned `mcp-for-blender` package for Claude Code and Pi; draw.io from its official desktop release.
- Playwright and `playwright-cli` under `~/.local/share/pi-playwright`, with Chromium.
- openssh-server, cmatrix, Graphviz, tmux, btop, htop, ncdu, ranger, tig, glab, Xvfb, yt-dlp, OBS Studio, Kdenlive, nload, and cava.
- JetBrains Mono, Monofur, 3270 and HeavyData Nerd Fonts and Courier Prime; RossPlunkett/nvim and Matt Pocock's curated agent skills.

APT, Homebrew, Flatpak, and project inventories live in `manifests/`. Other official installer recipes live in `scripts/` and `lib/install.sh`. Package-manager dependencies are not a second curated application inventory.

## CLI skills: upstream first, bundled fallback

`scripts/install-skills.sh` downloads the sources in `manifests/skills.tsv`. It prefers each requested upstream skill directory. If the download fails or that directory no longer contains `SKILL.md`, it uses the complete bundled copy in `fallback-skills/` and logs that fallback explicitly. A fallback is a recovery snapshot, not the preferred update source.

The inventory includes **bro**, **wayfinder**, **grill-me**, **Matt Pocock's tdd**, **pstack unslop**, and the installed **Caveman and Ponytail skill families**, alongside the existing Matt Pocock baseline. **agentic**, **show-me** and **runoffice** have no upstream: they are marked `bundled` and always install from `fallback-skills/personal/`. **rofdev** and **officedev** deliberately stay out of this repository; copy them from their project repositories' master. Source URLs, bundled snapshot provenance, and licenses are recorded in [fallback-skills/README.md](fallback-skills/README.md).

Selected copies live directly in **`~/.agents/skills`**, the one shared skill directory Pi and OMP discover automatically. No per-skill directories or links are created in `~/.pi/agent/skills` or `~/.omp/agent/skills`. Claude, Codex, and OpenCode receive compatibility links to these same shared copies, not extra copies. Existing installer-owned native links and the old backing store are retired during migration; independently managed custom skills are preserved. Downloading skill content does not execute its scripts or install the source repository's full plugin, hooks, services, or MCP integration.

To refresh only skills, run `./scripts/install-skills.sh`. To refresh bundled fallbacks, review the upstream changes and update their copies and provenance together; bootstrap never rewrites the repository's fallback snapshots.

## Pi: portable personalized setup

Bootstrap applies the complete recorded Pi profile through `scripts/install-pi.sh`. For Pi-only installation, restoration, authentication, customization inventory and verification, read **[pi/README.md](pi/README.md)**. The self-contained `pi/` package includes the Felix Night theme, OMP-style editor, working animation, visible session title and auto-namer, shared agent instructions, browser-test prompt, pinned subagents and Claude bridge configuration. Root `AGENTS.md` directs agents to this guide; runtime instructions reach Pi parents and children in any working directory. Credentials and sessions stay per machine.

This records the trusted workstation's automatic project trust and subagent authority settings; review the guide's safety notes before applying it to unfamiliar repositories. Keep the checkout in place because Pi loads its local package from here.

## Shell and desktop preferences

GNOME Terminal uses a black background, **cyan text `rgb(59,201,196)`**, Monofur Nerd Font Mono 12, 7% transparency, no scrollbar/bell, and a hidden menubar. CopyQ's pin/tag command preferences are recorded; clipboard history is not.

`o` is installed in `~/.local/bin`. **Super+D → o → Enter** opens GNOME Terminal and visibly types the workspace change and OMP command through xdotool. Its default workspace is `~/dev/ross-o-fone/csoundfreak`; `ROF_WORKSPACE` changes the parent workspace and `O_KEY_DELAY_MS` changes typing speed. A failed workspace change must not launch OMP in the wrong directory. Keep focus on the new terminal while the keystrokes run.

Bash retains its caller's working directory rather than automatically entering a project. The `csf`, `rofs`, `sauce`, build/run aliases, and `cdd` picker remain. **Super+Q's old development macro and Super+G's karaoke macro are removed.**

**Super+Shift+X intentionally force-kills window-owning processes**, rather than asking applications to save or shut down. Screenshot keys remain Ctrl+Alt+S (full) and Ctrl+Alt+Shift+S (region).

`chrome-clean` remains an explicit helper. It deletes the Chrome Default profile's session-recovery data before launching Chrome; do not use it when you want session restoration.

Links open through `chrome-clean-link`, the default browser handler: a new `chrome-clean` window on the next empty bspwm desktop (created if all are occupied), or the next unused numbered i3 workspace. It detects the running window manager; another desktop opens the browser without workspace manipulation.

**`office-5379`** runs the 5379's local Agent Office without n8n (`AGENT_OFFICE_N8N=off`), from its own install clone `~/agent-office-5379` (a clone of `RossPlunkett/new-agent-office`, `dev`), on `localhost:4900`: `office-5379 install` clones and builds it, `update` stops it if running, fast-forwards the clone to `origin/dev` (moving an older clone off `main`, forward only), rebuilds and restarts it if it was running, `start|run` starts it in the background, `stop|quit|exit` stops it and everything it started, `status` and `log` report. State is in `~/.agent-office-5379`, floors in `~/office-5379/floors`.

**Super+D → office** (`office-open`) opens the Agent Office in a Chrome incognito window on the current desktop. It reuses a live tunnel on `localhost:4600`, otherwise starts `~/dev/new-agent-office/scripts/startOffice.sh --no-open` in the background (log: `$XDG_RUNTIME_DIR/office-tunnel.log`) and waits up to 30s. The tunnel stays up after the window closes; stop it with `pkill -f "railway.sh open --name oaken-delta"`. `OFFICE_REPO` and `OFFICE_PORT` override the checkout and port. `office-open next` or `office-open <desktop>` instead puts the window, fullscreen, on the first empty desktop of the focused monitor or the named one (created if absent). It detects the running window manager (`wmctrl -m`, then the process list), falling back to bspwm, then i3; `OFFICE_WM=bspwm|i3` forces one. The `/runoffice` skill uses this.

Automatic locking remains enabled, and the screen turns off after 25 minutes idle. **To keep a machine awake for unattended agents, run `./scripts/install-always-on.sh`** (`--disable` undoes it): it blocks automatic sleep while logged in, ignores the lid and turns off Cinnamon's idle sleep. Bootstrap never applies it. Displays use i3 and X defaults; per-desk monitor layouts are not recorded here.

## bspwm rice session

A third login session, **bspwm**, sits beside Cinnamon and i3 without touching either: an animated tiling desktop with transparent, blurred terminals and opaque, unblurred ordinary apps; it has 14 switchable rices taken from Omarchy's themes (Osaka Jade is the default). Choose it at the login screen.

- `dotfiles/bspwm/bspwmrc` starts the session; `dotfiles/rice/` holds the keybindings (`sxhkdrc`, i3's keys plus the ones below), the `rice-*` scripts, templates for kitty, polybar, rofi, picom and dunst, and one `theme.env` per rice.
- **Rices:** `Super+T` picks one with previews, `Super+Shift+T` steps to the next, or click the rice name on the bar. Kitty, the bar, borders, gaps, launcher, notifications and running Neovim restyle in place.
- **Wallpapers:** `Super+B`/`Super+Shift+B` step through the current rice's wallpapers, `Super+Alt+B` picks one, or scroll on the rice name. Each rice remembers its last wallpaper.
- **Neovim:** `RICE_NVIM` is set only in this session, so the colorscheme follows the rice there and nowhere else. RossPlunkett/nvim's `init.lua` loads the hook.
- **Wallpaper images** are Omarchy's artwork and stay out of Git: `manifests/wallpapers.tsv` pins each to an Omarchy commit and `scripts/install-rice.sh` downloads and scales them.
- **picom v13** is built from source into `~/.local/bin` by `scripts/install-picom.sh`; Mint's v10 has no animations.
- **kitty** comes from kitty's own installer into `~/.local/kitty.app` (`scripts/install-kitty.sh`); Mint's 0.32 sends Backspace twice in Pi.
- Rendered files (`~/.config/rice/current/`) and display layouts stay local. Put xrandr lines for a particular desk in `~/.config/bspwm/local.sh`, which `bspwmrc` sources when present.
- To add a rice, create `dotfiles/rice/themes/NAME/theme.env` with the same keys as the others and list its wallpapers in the manifest.

## Low-latency audio

Bootstrap runs `scripts/install-audio.sh` so the Ross-o-Fone native host gets low latency out of the box. It does three things:

- adds you to the `pipewire` group, which PipeWire's own `limits.d` file grants realtime priority 95 and locked memory;
- installs a GRUB drop-in, `/etc/default/grub.d/60-low-latency-audio.cfg`, that boots the kernel with `preempt=full threadirqs`;
- enables `cpu-performance.service`, which sets the **performance** CPU governor at boot so the CPU does not clock down in the middle of an audio buffer. This costs battery life on laptops. The unit writes the governor directly because, on the X230 (`intel_pstate` in passive mode, no HWP), power-profiles-daemon's performance profile changes nothing.

Log out to get realtime priority and reboot for the kernel options. `./doctor.sh` shows anything still pending. Undo everything with `./scripts/install-audio.sh --disable`.

The host itself, `npm run native-audio:host` in csoundfreak, runs under `pw-jack` with a 128-sample quantum at 48 kHz (2.7 ms) and selects JACK on its first run. Set `ROF_JACK_PERIOD=256` if audio drops out. The rest of the desktop keeps PipeWire's default 1024-sample quantum. On felixpad (ThinkPad X230) the Release host held 128 with no xruns after startup.

## Early OOM killer

Bootstrap runs `scripts/install-earlyoom.sh`, which installs `earlyoom`, writes `dotfiles/earlyoom/earlyoom` to `/etc/default/earlyoom` (backing up the package's file once) and restarts the service. It sends SIGTERM to the biggest process when available RAM is at or below 8% and free swap at or below 10% (SIGKILL at half that), preferring Chrome and avoiding Pi, Claude, the office's terminals, the desktop, sshd and the container and network daemons (see the file's comments). `node` is in neither list because the office server is also named `node`. On the 8 GB X230 the kernel's own OOM killer only fired after the desktop had frozen, during browser benchmarks and agent runs. The regexes stay unquoted because systemd passes quote characters through literally. `./doctor.sh` checks it; `./scripts/install-earlyoom.sh --disable` stops it and restores the backup.

## Per-machine Blender graphics

Blender 5.2 requires newer graphics than Intel HD Graphics 4000 provides: that GPU reports OpenGL 4.2, below the [current Blender requirements](https://www.blender.org/download/requirements/). On felixpad, the default render crashed; Mesa software OpenGL successfully rendered the same scene. Software graphics retain Blender 5.2 compatibility but use CPU resources and can be substantially slower.

Enable the user-approved software launcher on that machine:

```bash
./scripts/install-blender.sh --software-rendering
```

This records a local marker at `~/.config/mint-dev-config/blender-software-rendering` and makes `~/.local/bin/blender` set `LIBGL_ALWAYS_SOFTWARE=1` only for Blender. Normal bootstrap reruns preserve the choice. Other machines use the ordinary hardware launcher by default. To return to hardware rendering after verifying compatible hardware:

```bash
./scripts/install-blender.sh --hardware-rendering
```

## Machine-specific setup

Bootstrap runs `scripts/install-machine.sh`, which runs every script in `machines/<model>/` for the DMI product version (`ThinkPad X230` → `machines/thinkpad-x230/`). Other models do nothing. `--disable` passes through and undoes each script.

**ThinkPad X230 fingerprint for sudo.** The Upek TouchChip reader (`147e:2020`) is already driven by libfprint's `upektc_img` driver; no extra driver is needed. `machines/thinkpad-x230/fingerprint.sh` installs fprintd and Mint's Fingwit and enables the Fingwit PAM profile in place of the plain fprintd one. `sudo` and polkit prompts wait 15 seconds for a swipe, then fall back to the password; SSH never uses the fingerprint. The LightDM login screen deliberately keeps the password (Fingwit's `login-enabled` stays off), because a fingerprint login cannot unlock the GNOME login keyring. i3lock does not handle fingerprint prompts well; type the password there. Enroll a finger by hand with `fprintd-enroll` (or the Fingwit app); `./doctor.sh` reports enrollment. Undo with `./machines/thinkpad-x230/fingerprint.sh --disable`.

## Agent Office program

`dotfiles/local-bin/agent-office` (linked to `~/.local/bin/agent-office` by `install-config.sh`) runs the office in `~/dev/new-agent-office`'s fork on this machine from the command line: `agent-office install` clones and builds the office into the machine's install clone and installs the worker tools (asks for sudo); `update` fast-forwards that clone to origin's `dev` (switching an older clone off `main`, forward only), rebuilds and restarts it if it was running; `start` (or `run`) starts it in the background; `stop` (or `exit`, `quit`) stops it and its agents, saved work kept; `status` and `logs [-f]` show it. The port, install clone, office data and branch belong to the machine: the table in the script is keyed by the DMI product, so this ThinkPad X230 runs on port 4700 from `~/agent-office-x230`. An office started by hand from that clone is found and stopped too, and nothing else is ever signalled. `tests/test-agent-office.sh` covers the failure paths without touching a running office.

## Exclusions and machine state

Do not provision T3 (desktop, CLI, service, shortcuts, or URL handler), Zig, karaoke projects/workflows, Antigravity, REAPER, neofetch, ChatGPT desktop, Input Leap, or Steam/games. Excluded tools already present on this machine are left alone. Previously managed old workflow and T3-keybinding links are backed up when configuration is reapplied; independently managed files are not removed.

Do not copy browser profiles, clipboard history, application sessions, Docker images/volumes, Android signing keys, Tailscale state, SSH keys, or authentication databases. Provider and service sign-ins are per machine. Git identity and GPU drivers are per machine.

Private environment values belong in `~/.config/mint-dev-config/private.env`, outside this repository. The managed Bash file loads it when present. The existing OpenRouter key was moved there on felixbox and felixpad before publication; it is not included in the shared configuration. Keep this file mode `0600` and never add it to Git. Configure credentials separately on future machines.

## Remote setup over Tailscale

The new machine must first have Mint 22.3 installed, join the Tailnet, and expose an approved SSH login with sudo access. Tailnet membership alone does not provide a shell. Follow [AUTH_CHECKLIST.md](AUTH_CHECKLIST.md) for SSH or Tailscale SSH and per-machine authentication. No login state from this workstation is needed for bootstrap. Session selection and actual graphical bindings still need checking on the new machine.

## Maintenance and verification

Pull and rerun bootstrap to apply selected tools and configuration. Existing project checkouts are not automatically pulled over local work. Existing non-symlink skills are preserved. Changing the package inventories does not uninstall software.

```bash
./tests/test.sh
./tests/test-pi.sh
node tests/test-pi-extensions.mjs  # requires installed Pi peers; no model calls
bash -n bootstrap.sh doctor.sh install-config.sh lib/install.sh scripts/*.sh machines/*/*.sh tests/test.sh
./scripts/secret-scan.sh
```

Behavior checks exercise dry-run isolation, configuration backup/idempotence, retirement of owned links, shared-skill migration, and shell working-directory preservation. The secret scanner reports matching file names without printing potential secret values; it detects only selected patterns and is not a complete credential audit.
