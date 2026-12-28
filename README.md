# Mint development workstation

Rebuild this development environment on **Linux Mint 22.3 or 27, x86-64**, with **i3 as the daily-driver session**. Keep Cinnamon installed as a fallback: the bootstrap adds i3 without removing Cinnamon or changing the login manager's session selection.

## Install

**For a new laptop with an Agent Office, follow [A new machine with an Agent Office](#a-new-machine-with-an-agent-office).** The rest of this section is about the workstation itself.

Start with a normal Mint 22.3 or 27 installation (Cinnamon edition) and internet access. Install Git, then clone this repository:

```bash
sudo apt-get update
sudo apt-get install -y git
git clone https://github.com/rossplunkett/mint-dev-config.git ~/mint-dev-config
cd ~/mint-dev-config
./bootstrap.sh --dry-run --with-projects
./bootstrap.sh --with-projects
```

`--with-projects` checks out csoundfreak, the Ross-o-Fone server, Sauce, drift-native, drift, drift-reference, lore and life-sauce under `~/dev/ross-o-fone`, and new-agent-office under `~/dev`. Each clone starts on its `dev` branch where the repository has one, and on `main` otherwise; existing checkouts keep their branch. Use `--skip-build` to clone without running project dependency installs, the initial JUCE desktop build or the Wicked Engine build. Private checkouts are deferred until GitHub CLI authentication is ready; finish [AUTH_CHECKLIST.md](AUTH_CHECKLIST.md), then rerun bootstrap.

Existing configuration is backed up under `~/.config-backups` before repository links replace it. Repeat runs are supported. This is an installation recipe, not an uninstaller: excluding a tool does not remove an independently installed copy or its data from an existing machine.

Log out and select **i3** at the login screen. Log out or reboot after Docker group changes. Run `./doctor.sh` from an interactive terminal after setup: it looks at this computer and names what is missing.

### A new machine with an Agent Office

**From a computer that is set up already**, in the same home network, by cable or Wi-Fi. This is the way to do it:

1. Install Linux Mint 27, Cinnamon edition, on the new computer, and give it its own computer name: it becomes the name of its office. Log in, and connect it to the network.
2. On the finished computer, in a terminal: `new-machine`. It shows one short line. The new computer gets this one's time zone; for another: `new-machine --timezone Europe/Berlin`.
3. On the new computer, open a terminal, type that line by hand, and then that computer's own password, once. When it says "Done", you can walk away from it. Do the same on every other new computer; they are set up at the same time.
4. Back at the finished computer, approve the Tailscale page that opens for each. Then it installs everything over there by itself, which takes half an hour or more.
5. Long before that ends, it asks once whether you want to sign in now. On yes the pages open here one after another: GitHub, Claude, Codex, Pi. The code is on the screen and already in the clipboard: paste it, approve, and the next one comes. Claude's page shows a code instead: copy it, and it is taken from the clipboard. `n` leaves one for later.
6. When the installation is done it asks for a password for the office, and makes it.
7. At the end it takes back what it opened there, and says so. Restart the new computer when it suits you, and at the login screen choose **i3**, **bspwm** or plain **Cinnamon**, not Cinnamon (Wayland). At https://login.tailscale.com/admin/machines choose **Disable key expiry** from its menu.

Codes last 15 minutes, so no sign-in page opens before you say yes, and an expired code is offered anew once. If OpenAI's page says that sign-in by code is switched off, type `b`: Codex and Pi then go through the browser. An agent can run `new-machine sign-in <name> <which>` for you: it opens the page, says the code in one line, and ends when you have approved. Making an office stays yours.

Stopped anywhere, type `new-machine` again: it goes on. `new-machine status` says how far each computer is and which are still open; `log <name>` shows what one did, `run <name> <command>` runs something there, `sign-in <name>` does the sign-ins that are missing and `sign-in <name> codex` that one, `office <name>` makes the office, `finish <name>` closes one, and `close` lets no more in.

What it opens, and what is trusted:

- **On the finished computer**, for three hours, a small web server on its own private networks, not on Tailscale or any public address. It gives a readable script, with nothing secret in it, to whoever has the four digits in the line; an address that guesses wrong five times is refused.
- **On the new computer**, a key that works from the finished computer's address only, and sudo without a password. `finish` takes both back. If it never comes to that, both end by themselves after a day, also when the computer was off meanwhile. The key is made for this once and deleted here when the last computer is closed.
- **The line itself is plain http.** Somebody who already controls your home network, its router or your Wi-Fi's traffic, could change the script on its way, as with any http download. Use it at home, not in a café. From then on everything goes over ssh, and only to the computer whose own key came with the line.
- **The new computer is trusted with the sign-ins you approve for it.** It can have only the sign-in pages of Tailscale, GitHub, Claude and OpenAI opened here, at addresses written in `new-machine`; for Tailscale, Claude and OpenAI's browser sign-in, only the part that stands for its own sign-in comes from there. Approve a page only while you are setting that computer up, and only if it names GitHub CLI, Claude Code or Codex.
- **A code** from there reaches the screen and the clipboard only if it looks exactly like one, and is taken out of the clipboard afterwards. A clipboard history, such as CopyQ's, may still list it; it is used up or expired by then. No code of Claude's and no token is shown, logged or kept here. While Claude's page is open, the clipboard is read to find its code.
- **GitHub's sign-in** is kept in a file there that only you can read (`gh --insecure-storage`), because an office that starts before anybody logs in can't open the desktop's keyring. If git there has no name and address for commits, it gets those of the finished computer.

**Without another computer at hand**, on the new one itself, in this order:

1. Write Linux Mint 27, Cinnamon edition, to a USB stick. Start the laptop from it and install Mint. Give each laptop its own computer name: it becomes the name of its office, unless you type another.
2. Connect it to the internet, open a terminal, and type:

   ```bash
   sudo apt-get update
   sudo apt-get install -y git
   git clone https://github.com/rossplunkett/mint-dev-config.git ~/mint-dev-config
   cd ~/mint-dev-config
   ./bootstrap.sh
   ```

3. Restart the laptop. At the login screen choose **i3**, **bspwm** or plain **Cinnamon**, not Cinnamon (Wayland).
4. Open a terminal and sign in to Claude, whose agents work in the office: `claude auth login`
5. Type `agent-office setup`. First it asks everything:
   - your GitHub sign-in, in the browser;
   - a name for the office;
   - this laptop's own password, to install things;
   - your Tailscale sign-in, by a link, with the account your other machines use;
   - a password for the office, twice.

   Then it says "That is all I need from you" and works alone. It ends with the office's address and with what is left to do, if anything.
6. Open the address and sign in with the office's password. It is ready to work, with the settings of your head office. Only if `setup` says it could not take those over, say hello to the agent on the Intake floor, which asks you a few questions first.
7. At https://login.tailscale.com/admin/machines choose **Disable key expiry** from the laptop's menu, or it drops out after some months.

If `setup` stops, or you stop it, type `agent-office setup` again. It goes on where it was and does nothing twice. Where the laptop slept while it worked, it may need the laptop's own password once more, and says so.

A laptop installed again gets its old office back: give it the old name. While that office is off, `setup` asks whether this is its computer, installed again, and on yes uses its repository and its place in the list as they are. An office that is on is never taken over. Before the Tailscale sign-in it says how to remove the laptop's old entry there, if that one is not connected, so that the new one gets its name, and waits. If you skip that, Tailscale calls the laptop `<name>-1`: everything works, and `setup` says once how to rename it. After a setup that stopped halfway, before the office was in the list, it asks the same question about the saved data it finds under that name.

What it does: it clones and builds the office's `dev` branch in `~/agent-office-<name>`, makes the private repository `agent-office-data-<name>` beside your other offices' data, adds the office to your list of offices, writes down there what the machine is and can do (`machine-profiles/<name>/`: model, processor, memory, graphics card, disk, how many workers and why; what is there already is never changed), gives it the settings of your head office but for what is only that machine's, has it start with the computer, starts it, turns on its voice if one of your offices makes the voices, and looks whether the offices that are on are linked. The machine's own settings are in `~/.config/mint-dev-config/office`, outside this repository. An agent cannot run it.

### Mint 22.3 and 27

| | Mint 22.3 "Zena" | Mint 27 "Adrien" |
| --- | --- | --- |
| Built on | Ubuntu 24.04, `noble` | Ubuntu 26.04, `resolute` |
| Python | 3.12 | 3.14 (the voice parts keep 3.12, through uv) |
| Java (`default-jdk`) | 21 | 25 |
| PipeWire, WirePlumber | 1.0, 0.4 | 1.6, 0.5 |
| X11 desktops, LightDM | yes | yes, beside a new **Cinnamon (Wayland)** session |

`lib/release.sh` is the one place that lists the supported releases. Bootstrap refuses every other one before it changes anything: older and later Mint releases (27.1 too, until it is added there), LMDE, and Ubuntu itself. Both releases use the same `manifests/apt.txt`, whose names all exist in both; the Docker and Tailscale repositories follow the release. On Mint 27, choose **i3**, **bspwm** or plain **Cinnamon** at the login screen: the number pad, dictation's typing and the window shortcuts need X11, and do not work in Cinnamon (Wayland).

## Recorded software

- i3, GNOME Terminal, dmenu, CopyQ, screen locking, screenshot tools, and portable Bash configuration; Cinnamon remains available.
- APT development tools, JUCE and PipeWire/JACK/ALSA dependencies with [low-latency audio](#low-latency-audio) settings, Wicked Engine build/runtime dependencies (SDL2, Vulkan, lld), Android prerequisites (adb, JDK), **ripgrep owned by APT**, and Docker Engine/CLI, containerd, Buildx, and Compose.
- Tailscale, Chrome and Scrivano (user Flatpak). Android Studio, on a computer with a screen (`--skip-android-studio` leaves it out); `./scripts/install-android-studio.sh` installs or updates it from Google's page. Where there is an NVIDIA card and no driver yet, the driver Ubuntu recommends. Rust is not part of bootstrap: `./scripts/install-rust.sh` installs or updates it, and with `--laravel` also Laravel for Rust's command, PostgreSQL and Redis, which listen on this machine only. Nor are the ESP32 tools: `./scripts/install-esp32.sh` installs `arduino-cli` with Espressif's boards and Bounce2 (about 9 GB), and with `--idf` also ESP-IDF (`idf.py`, `esptool`). They are on tc2, the machine that programs the boards.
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

The inventory includes **bro**, **wayfinder**, **grill-me**, **Matt Pocock's tdd**, **pstack unslop** and **blast-radius**, and the installed **Caveman and Ponytail skill families**, alongside the existing Matt Pocock baseline. **agentic**, **show-me**, **runoffice**, **_kk** (typed `/_kk`: do it and push it without asking), **kick** and **catch** have no upstream: they are marked `bundled` and always install from `fallback-skills/personal/`. **rofdev** and **officedev** deliberately stay out of this repository; copy them from their project repositories' master. Source URLs, bundled snapshot provenance, and licenses are recorded in [fallback-skills/README.md](fallback-skills/README.md).

Say **"smart compact"** and a long Claude Code session makes itself small again: it writes a short handoff, types `/compact` into its own terminal (kitty or tmux), reads the handoff and goes on. Claude Code has no way of its own for that, so `fallback-skills/personal/smart-compact/scripts/compact-self` does the typing, only when the turn is over and the input line is empty. Its log is `~/.local/state/smart-compact/log`. Agent Office gets its own (card x230/new-agent-office/pcjb).

Say **"kick"** to close a session: the agent writes the task down in `temporary-handoffs/` of the repository being worked on, commits only that file and pushes it. Say **"catch"** in a new session, on any machine, to go on from the newest one. The git half is `fallback-skills/personal/kick/scripts/kick-git`, which never touches the checkout, index or local branch; `tests/test-kick.sh` covers it.

Where a skill lives decides who sees it:

- **`~/.agents/skills`**: every agent. Codex, Pi, OMP and OpenCode read it directly.
- **`~/.claude/skills`**: Claude Code only, including the skills synced from claude.ai.

Claude cannot read the shared folder, so **run `sync-skills` after adding or removing a shared skill** by hand; it links them into Claude's folder. The installer runs it itself. `agent-office setup`, `install` and `update` link the office's own **talk-to-me**, **interview-me**, **zoom-in** and **other-machines** in from its checkout, unless you have a skill of that name; say "talk to me" in any session to hear its answers, or ask for something on another of your machines. OMP's and OpenCode's reading of Claude's folder is switched off (`dotfiles/omp/config.yml`, `OPENCODE_DISABLE_CLAUDE_CODE_SKILLS`); on a machine that already had an OMP config, copy its `skills:` block across. OMP does not list those two keys in `omp config`, so check after signing in that it shows no Claude-only skills. Independently managed custom skills are preserved. Downloading skill content does not execute its scripts or install the source repository's full plugin, hooks, services, or MCP integration.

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

**`office-5379`** runs the 5379's local Agent Office without n8n (`AGENT_OFFICE_N8N=off`), from its own install clone `~/agent-office-5379` (a clone of `RossPlunkett/new-agent-office`, `dev`), on `localhost:4900`: `office-5379 install` clones and builds it, `update` stops it if running, fast-forwards the clone to `origin/dev` (moving an older clone off `main`, forward only), rebuilds and restarts it if it was running (see Tailscale below; `install` and `update` also put `office-tasks` and `office-workers` in `~/.local/bin`), `tailscale` signs in to it, `start|run` starts it in the background, `stop|quit|exit` stops it and everything it started, `status` and `log` report, and `voice ...` is the office's own voice command. State is in `~/.agent-office-5379`, floors in `~/office-5379/floors`.

**Super+D → office** (`office-open`) opens the Agent Office in a Chrome incognito window on the current desktop. It reuses a live tunnel on `localhost:4600`, otherwise starts `~/dev/new-agent-office/scripts/startOffice.sh --no-open` in the background (log: `$XDG_RUNTIME_DIR/office-tunnel.log`) and waits up to 30s. The tunnel stays up after the window closes; stop it with `pkill -f "railway.sh open --name oaken-delta"`. `OFFICE_REPO` and `OFFICE_PORT` override the checkout and port. `office-open next` or `office-open <desktop>` instead puts the window, fullscreen, on the first empty desktop of the focused monitor or the named one (created if absent). It detects the running window manager (`wmctrl -m`, then the process list), falling back to bspwm, then i3; `OFFICE_WM=bspwm|i3` forces one. The `/runoffice` skill uses this.

**Super+D → sesh** (or `sesh` in a shell) opens the TODO agent's live Claude Code session in a new kitty window on the current desktop, `sesh next` on the next free bspwm desktop. It needs this machine's office installed and running (`agent-office update` if it says it is too old).

**Machines stay awake, with the screen lit and unlocked, by default:** bootstrap runs `scripts/install-always-on.sh`, which blocks automatic sleep while logged in, ignores the lid, and turns off screen blanking, dimming and locking in Cinnamon, i3 and bspwm. Anyone with physical access gets the logged-in session. `./scripts/install-always-on.sh --disable` restores sleep and locking. Displays use i3 and X defaults; per-desk monitor layouts are not recorded here.

## bspwm rice session

A third login session, **bspwm**, sits beside Cinnamon and i3 without touching either: an animated tiling desktop with transparent, blurred terminals and opaque, unblurred ordinary apps; it has 14 switchable rices taken from Omarchy's themes (Osaka Jade is the default). Choose it at the login screen.

- `dotfiles/bspwm/bspwmrc` starts the session; `dotfiles/rice/` holds the keybindings (`sxhkdrc`, i3's keys plus the ones below), the `rice-*` scripts, templates for kitty, polybar, rofi, picom and dunst, and one `theme.env` per rice.
- **Rices:** `Super+T` picks one with previews, `Super+Shift+T` steps to the next, or click the rice name on the bar. Kitty, the bar, borders, gaps, launcher, notifications and running Neovim restyle in place.
- **Wallpapers:** `Super+B`/`Super+Shift+B` step through the current rice's wallpapers, `Super+Alt+B` picks one, or scroll on the rice name. Each rice remembers its last wallpaper.
- **Singing agents:** `Super+M` goes to the window where you play what the agents say, wherever it is, and pressed again back to the window you came from. The program is new-agent-office's `agent-singer/`; link that folder to `~/dev/agent-singer`.
- **Neovim:** `RICE_NVIM` is set only in this session, so the colorscheme follows the rice there and nowhere else. RossPlunkett/nvim's `init.lua` loads the hook.
- **Wallpaper images** are Omarchy's artwork and stay out of Git: `manifests/wallpapers.tsv` pins each to an Omarchy commit and `scripts/install-rice.sh` downloads and scales them.
- **picom v13** is built from source into `~/.local/bin` by `scripts/install-picom.sh`; Mint 22.3's v10 has no animations, and 27's v12.5 is not the version the templates are written for.
- **kitty** comes from kitty's own installer into `~/.local/kitty.app` (`scripts/install-kitty.sh`); Mint 22.3's 0.32 sends Backspace twice in Pi, and both releases get the same current kitty.
- Rendered files (`~/.config/rice/current/`) and display layouts stay local. Put xrandr lines for a particular desk in `~/.config/bspwm/local.sh`, which `bspwmrc` sources when present.
- To add a rice, create `dotfiles/rice/themes/NAME/theme.env` with the same keys as the others and list its wallpapers in the manifest.

## Talking to the machine

The office's robot voices (`./scripts/install-robot-voices.sh`; bootstrap runs it): eSpeak NG, unpacked from Ubuntu's packages without sudo, and SAM from npm, for when the good voices are away or not wanted. SAM's rights are unclear, so it is only installed and never copied into a repository.

Dictation, like Wispr Flow (`./scripts/install-voice.sh`; bootstrap runs it): run `voice-type`, talk, and run it again. What you said, without the ums, is typed wherever the cursor is. `voice-type cancel` drops it. A recording that could not be written down is kept in `~/.local/state/voice-type`; `voice-type again` types the newest. It also tells the sound system never to remember a mute for the office's voice (`dotfiles/wireplumber`): one muted line would silence every later one.

Talk for as long as you like: a long recording is written down in pieces while you still talk. Your words are typed letter by letter, and wait while a key of the number pad, Shift, Ctrl, Alt or Super is held, so beginning the next dictation loses none of them (`voice-typist`). The text of the last twenty is in `~/.local/state/voice-said`; no sound is kept once it is typed.

**Hold 7 on the number pad, talk, and let go** does the same in whatever window is in front, such as a terminal with Claude Code, with or without the office (`voice-key`, Num Lock on, X11). 7 does not press Enter; **8** does the same and then presses it. Tap one twice and nothing has to be held; to end that, tap 7 twice (typed), 7 three times quickly or a second time held for half a second (typed and sent), or 8 twice (sent). One tap alone changes nothing. Two notes go up when it starts and down when it ends. While you talk, whoever speaks to you is silent, and goes on three quarters of a second after; a short tap ends it for good. **5** is 7 and **6** is 8 for a faster answer: after either, the office says everything in its robot voices and asks nothing of the good ones, also on `voice say`; after 7 or 8 it is the good voice again. A message by keyboard changes nothing (`voice-type` leaves the choice in `$XDG_RUNTIME_DIR/voice-type/answers`). With Num Lock off all four are the program's. The rest of the number pad is the office's.

- Speech becomes text on this machine (`voice-listen.service`, Parakeet, on four threads of the processor; no graphics card). Recordings are deleted at once.
- The model (0.7 GB to download, 0.8 GB in memory) is there only while it is used: it loads as you press the key, while you already talk, and is gone after five quiet minutes, sooner when the machine runs short of memory, never while you talk. `voice-type unload` frees it now. `curl -s localhost:8182/health` says whether it is loaded.
- Names it should know go in `~/.local/share/voice-listen/words/mine.json`: `{"names": ["Drift Native"], "heard": [["Dana", "Data"]]}`, where `heard` is what it wrote and what you meant. An Agent Office adds its own.
- `voice/` has the service and its installer; the same files are in the Agent Office's repository, which shares the service: change both.
- Only the text goes to Haiku, through your Claude sign-in, to be tidied. `VOICE_TYPE_RAW=1` skips that.
- `--speak` also starts the voices for `agent-voice` and the office's crew (`voice-speak.service`, OmniVoice; wants an NVIDIA card). Voices live in `~/.agent-voice/voices/<name>/` and stay out of this repository, which is public: no recording, no copy of a voice and none of its words.
- `--disable` removes both services.
- Both start with the machine, except where its Agent Office hosts the voices (`agent-office voice host`): there they start and stop with the office ([Agent Office program](#agent-office-program)), and dictation works while it is on.

### One desk: everything goes quiet while you talk

While you talk to one computer, all of yours pause what plays (whatever shows itself to the desktop as a media player, Chrome with YouTube too) and mute every output; when you are done the sound comes back and what was paused goes on. One user service on each computer (`one-desk`, `scripts/install-one-desk.sh`, also without anybody signed in at the screen; `--disable` takes it away). The computers are the ones Tailscale lists as yours; they hear each other over it and nobody else, and nothing has to be opened in the firewall.

- What records your voice says so: the number pad's keys, dictation, and the talk buttons of the Agent Office's page and phone. A tap of a key, shorter than a fifth of a second, does not. The office's voices wait while a computer is quiet.
- `one-desk status` says in one line what it does; `one-desk off` leaves this computer's sound alone (talking to it still quiets the others), `one-desk on` ends that.
- Chrome shows the desktop one player for all its tabs, the one used last. That one is paused and goes on; another tab that plays at the same time is only muted and runs on unheard, also when the one used last was already paused.
- What was muted or paused before stays so, and what you unmute or start yourself meanwhile stays so. Two talkers: back when both are done. A talker that is gone is given up after four seconds, a recorder that nobody ends after eleven minutes. After a crash, a restart or an unplugged device, what it had muted comes back.
- A computer that records what its outputs play (OBS with desktop sound) is left loud, as muting would silence the recording. A program that records another program's sound or a microphone, as a DAW does, hears it all the same. A program that takes a sound card past PipeWire (ALSA's `hw:` devices, which the Ross-o-Fone host offers as a choice of its own) is not reached.
- For programs: `one-desk talking NAME [--while PID]`, `one-desk done NAME`, `one-desk let-through [SECONDS]` for a note of their own; the program's own head says more.

### The number pad and the Agent Office

With Num Lock on, the number pad belongs to the Agent Office, in every program: hold `.` and talk. With Num Lock off, the program in front has it. It is switched on at every login; `num-lock keep` also keeps it on when a keyboard is plugged in or wakes up. **Super+N** (`num-lock`, in bspwm and i3) switches Num Lock, for keyboards without the key, and a notification says who has the number pad now.

- `scripts/install-voice-keys.sh` turns it on where an installed office has voice on (its own `agent-office voice keys on`), and changes nothing elsewhere. Bootstrap runs it, and so do `agent-office install` and `office-5379 install`. An office kept somewhere else: `./scripts/install-voice-keys.sh <checkout> <the folder it was started in>`.
- On a new machine `agent-office setup` turns the voice and the number pad on, when one of your offices makes the voices. By hand: `agent-office voice on`, then `agent-office voice keys on` in a terminal on the desktop. `agent-office voice keys off` undoes it.
- In an office that hosts the voices it starts and stops with the office, not with the desktop.
- It needs X11 (on Mint 27, any session but Cinnamon (Wayland)) and `python3-xlib`, which bootstrap installs.

## Low-latency audio

Bootstrap runs `scripts/install-audio.sh` so the Ross-o-Fone native host gets low latency out of the box. It does two things:

- adds you to the `pipewire` group, which PipeWire's own `limits.d` file grants realtime priority 95 and locked memory;
- installs a GRUB drop-in, `/etc/default/grub.d/60-low-latency-audio.cfg`, that boots the kernel with `preempt=full threadirqs`.

It leaves the CPU's speed alone, because a CPU at full speed turns the fans up over the music. Earlier versions kept it there with `cpu-performance.service`. Where that unit is still installed, `./doctor.sh` says so, and running `scripts/install-audio.sh` once removes it and gives the CPU's speed back to the system.

Log out to get realtime priority and reboot for the kernel options. `./doctor.sh` shows anything still pending. Undo everything with `./scripts/install-audio.sh --disable`.

The host itself, `npm run native-audio:host` in csoundfreak, runs under `pw-jack` with a 128-sample quantum at 48 kHz (2.7 ms) and selects JACK on its first run. Set `ROF_JACK_PERIOD=256` if audio drops out. The rest of the desktop keeps PipeWire's default 1024-sample quantum. On felixpad (ThinkPad X230) the Release host held 128 with no xruns after startup.

## Early OOM killer

Bootstrap runs `scripts/install-earlyoom.sh`, which installs `earlyoom`, writes `dotfiles/earlyoom/earlyoom` to `/etc/default/earlyoom` (backing up the package's file once) and restarts the service. It sends SIGTERM to the biggest process when available RAM is at or below 8% and free swap at or below 10% (SIGKILL at half that), preferring Chrome and compilers and avoiding Pi, Claude, the office and its terminals, the desktop, sshd and the container and network daemons (see the file's comments). `node` is in neither list. The office server was named `node` too until 26 December 2026, so nothing spared it: on that day a build filled tc1's memory and the office was ended. Since new-agent-office `aff2e48ed` it is named `agent-office`, which is on the list; an office that hasn't been updated since is still `node`. A change to `dotfiles/earlyoom/earlyoom` reaches a machine only when the script runs there, which asks for the password: `./doctor.sh` says where it is missing. On the 8 GB X230 the kernel's own OOM killer only fired after the desktop had frozen, during browser benchmarks and agent runs. The regexes stay unquoted because systemd passes quote characters through literally. `./doctor.sh` checks it; `./scripts/install-earlyoom.sh --disable` stops it and restores the backup.

## Network: cable, Wi-Fi and the tailnet

- **Cable and Wi-Fi at once.** `scripts/install-network.sh` (bootstrap runs it) lets each side answer only for its own address. Without it Linux lets the Wi-Fi answer for the cable's address, NetworkManager reports a conflict, and the cable carries nothing. It takes effect the next time the cable is plugged in.
- **`ssh <machine>`** goes over Tailscale when that machine answers there, whatever network either is on (`dotfiles/ssh/tailnet.conf`, copied by `install-config.sh` and included last in `~/.ssh/config`). Otherwise the router's own name for a machine wins and leads to its ordinary SSH. Machines not on the tailnet are reached as before. The keys of your machines come from Tailscale (`tailnet-host-keys`), so a new one is known at once and nobody has to confirm it.

## The clipboards of your other machines

`clip` alone says which machines can be reached and how to use it. For a person and an agent alike:

```bash
clip to oak              # this machine's clipboard, onto oak's
clip to oak elm          # onto several; clip to all: every machine that is on
git diff | clip to oak   # what is piped in
clip from oak            # oak's clipboard, onto this machine's
clip from oak --print    # written out here, for a pipe or a file; this machine's stays as it is
```

- Text and PNG images (a screenshot), up to 20 MB, byte for byte. When the source is empty or something goes wrong, the clipboard that was to change stays as it is, and the exit status is not 0. A machine that is off doesn't keep the others waiting.
- It reaches your own Linux machines on the tailnet, over ssh. Somebody has to be logged in to the desktop there. That machine needs `xclip` (bootstrap installs it), not `clip` itself.
- Passwords: `clip` never logs or stores the content, and never puts it in a command line. A clipboard manager is another matter: CopyQ keeps a history on the disk of the machine it runs on, and what `clip` brings there goes into it like anything copied by hand.

## Bell: one machine rings another

`bell <machine> <words>` puts one line into another machine's mailbox, and whoever runs `bell --listen` there hears it at once: how a Claude Code session on one machine wakes the one that waits for it. `bell` alone shows the last rings here. The mailbox is `~/.local/state/offsite/inbox`. A ring is a word from a program, never a person's yes, and no place for a password.

## Agents never ask

Bootstrap runs `scripts/install-never-ask.sh`: Claude Code and Codex run every command at once and never ask for permission, because nobody sits at these machines to answer. An agent can then do whatever your user can. What would still wait for a yes is refused, the chat goes on, and the refused call stands under `/permissions`. Claude Code also asks "Trust this folder?" once for each git repository, and an office's TODO agent cannot start before that is answered. `trust-own-folders` answers yes for your own ones: everything in `~/dev`, the projects of an office (`~/office-*/floors`), this configuration wherever it is, and an office's own program, data and codex. `trust-folders.timer` runs it every five minutes, so that a new repository is covered too; run it by hand when a session should start at once. Any other folder is still asked about. Code Mode is off, by `"CLAUDE_CODE_EXPERIMENTAL_CODE_MODE": "0"` under `env` in `~/.claude/settings.json`. It has to be in that file, because an office takes the variable out of its agents' environment. The files as they were stay beside them with `.before-never-ask` at the end.

For Code Mode on a machine that only writes code: `touch ~/.config/mint-dev-config/code-mode`, run `scripts/install-never-ask.sh`, then start `claude` once at a terminal and choose **Yes, turn on Code Mode** (**No** is preselected). Claude Code asks this once and no setting answers it. Until it is answered, an office's agent waits at it, and nobody sees that. To turn it off, remove that file and run the script again; conversations from Code Mode go on with the ordinary tools. A machine you talk with, or that verifies, stays without it.

With the projects, `scripts/link-dev-skills.sh` links each repository's development skill (`rofdev`, `driftdev`, `nativedriftdev`, `lifesaucedev`, `loredev`, `officedev`) for every agent. Run it again after an office has cloned its projects: the office's checkout is then the one that is used.

## Low-battery warnings

Bootstrap runs `scripts/install-battery-warn.sh`: a check every minute (`battery-warn.timer`) shows a warning that stays on screen at 15, 10 and 5%, since bspwm has no battery applet. Several batteries count as one. A machine without a battery gets no timer. `--disable` removes it.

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

## Agent Office program

`dotfiles/local-bin/agent-office` (linked to `~/.local/bin/agent-office` by `install-config.sh`) runs the office in `~/dev/new-agent-office`'s fork on this machine from the command line: `agent-office install` clones and builds the office into the machine's install clone and installs the worker tools (asks for sudo); `update` fast-forwards that clone to origin's `dev` (switching an older clone off `main`, forward only), rebuilds and restarts it if it was running; `start` (or `run`) starts it in the background; `stop` (or `exit`, `quit`) stops it and its agents, saved work kept; `startup on|off` is whether it starts with the computer; `status` and `logs [-f]` show it; `voice ...` is the office's own voice command. The port, install clone, office data and branch belong to the machine: a machine made with [`agent-office setup`](#a-new-machine-with-an-agent-office) has them in `~/.config/mint-dev-config/office`, runs on port 5100 or the next free one, and works as masterpad does below. For the two from before, the table in the script is keyed by the DMI product, so the ThinkPad X230 runs on port 4700 from `~/agent-office-x230`, and the Alienware m15 R3 (`masterpad`) on port 5000 from `~/agent-office-masterpad`, with its state in `~/.agent-office-masterpad` and its floors in `~/office-masterpad/floors`. An office started by hand from that clone is found and stopped too, and nothing else is ever signalled. `tests/test-agent-office.sh` covers the failure paths without touching a running office.

- `agent-office password` sets the password the office is signed in to with, as `office-5379 password` does. On masterpad the office does not start without one.
- **Tailscale.** The offices link over Tailscale only, and an office is opened from this machine and from your own Tailscale, not from the LAN or any other network. `agent-office tailscale` (`office-5379 tailscale`; without an office `scripts/install-tailscale.sh`) sets it up once per machine: started at boot, signed in under the office's name with SSH, this user may ask it things without sudo, and the office's page on `https://<machine>.<your tailnet>.ts.net` where the account allows certificates. It ends with the one thing to do on the web: switch off the machine's key expiry, or it drops out after some months. `status` and `./doctor.sh` say what is wrong with it and the command that puts it right. It never opens anything to the internet.
- **The update that brings this** (`agent-office update`, `office-5379 update`) is refused while Tailscale isn't up here, or an office in `~/office-codex` isn't on it, because it would cut those offices off. Nothing is stopped or changed then. `update --anyway` takes it nevertheless. An update is refused as well while the machine's heavy lock is held or an agent of the office has a command running, which it would cut off; it says which. `update --now` updates all the same.
- **An office that hosts the voices** (`agent-office voice host`) has them with it, on any machine in the table: `start` also starts the voices, speech to text and the number pad (when `agent-office voice keys on` gave it to this office), `stop` stops them, and `status` shows them. At boot the voices and speech to text come with the office, and the number pad at the login. While the office is stopped the graphics card is free.
- **It starts with the computer**, on every machine, whether or not anybody logs in. `install`, `update` and `setup` turn that on; `agent-office startup off` turns it off for good, `startup on` on again, and `status` says which it is and, when the office isn't there, what it waits for. `agent-office stop` keeps it off until the computer starts again or you type `agent-office start`. A small user service (`agent-office-startup.service`, started at boot because your user lingers) starts the office without waiting for the network or Tailscale, which the office takes when they come; without a password, where one is needed, it waits for that. At a login `~/.config/autostart/agent-office.desktop` adds the number pad, in Cinnamon, i3 and bspwm.
- **The office is a transient unit** of systemd's user manager (`agent-office-<machine>.service`): it outlives the terminal, starts again when it crashes (five times in two minutes and it stays down, and its voices with it), and leaves nothing behind when stopped. Its agents' terminals run beside it, in scopes of their own (`agent-office-ptys-<machine>_….scope`): `update` restarts only the office and the agents work on, while `stop` and `restart` end them too. An office still running from an older version of this program has its terminals in its own unit; `update` moves them out first (`scripts/spare-terminals.py`), and changes nothing where that fails. It gets the keys in `~/.config/mint-dev-config/private.env`, as a terminal does, but never an `ANTHROPIC_*` or `CLAUDE_*` one. On masterpad `office` is short for `agent-office`, and alone it shows the status.

## Exclusions and machine state

Do not provision T3 (desktop, CLI, service, shortcuts, or URL handler), Zig, karaoke projects/workflows, Antigravity, REAPER, neofetch, ChatGPT desktop, Input Leap, or Steam/games. Excluded tools already present on this machine are left alone. Previously managed old workflow and T3-keybinding links are backed up when configuration is reapplied; independently managed files are not removed.

Do not copy browser profiles, clipboard history, application sessions, Docker images/volumes, Android signing keys, Tailscale state, SSH keys, or authentication databases. Provider and service sign-ins are per machine. Git identity is per machine; a graphics driver that is there is left as it is.

Private environment values belong in `~/.config/mint-dev-config/private.env`, outside this repository. The managed Bash file loads it when present. The existing OpenRouter key was moved there on felixbox and felixpad before publication; it is not included in the shared configuration. Keep this file mode `0600` and never add it to Git. Configure credentials separately on future machines.

## Remote setup over Tailscale

The new machine must first have Mint 22.3 or 27 installed, join the Tailnet, and expose an approved SSH login with sudo access. `scripts/install-tailscale.sh` does the joining, for good. Tailnet membership alone does not provide a shell. Follow [AUTH_CHECKLIST.md](AUTH_CHECKLIST.md) for SSH or Tailscale SSH and per-machine authentication. No login state from this workstation is needed for bootstrap. Session selection and actual graphical bindings still need checking on the new machine.

## Maintenance and verification

Pull and rerun bootstrap to apply selected tools and configuration. Existing project checkouts are not automatically pulled over local work. Existing non-symlink skills are preserved. Changing the package inventories does not uninstall software.

```bash
./tests/test.sh
./tests/test-pi.sh
node tests/test-pi-extensions.mjs  # requires installed Pi peers; no model calls
bash -n bootstrap.sh doctor.sh install-config.sh lib/*.sh scripts/*.sh tests/test.sh
./scripts/secret-scan.sh
```

Behavior checks exercise the accepted Mint releases and what each one installs, dry-run isolation, configuration backup/idempotence, retirement of owned links, shared-skill migration, and shell working-directory preservation. The secret scanner reports matching file names without printing potential secret values; it detects only selected patterns and is not a complete credential audit.
