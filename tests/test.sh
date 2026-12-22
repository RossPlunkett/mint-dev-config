#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
fail() { printf 'not ok - %s\n' "$1" >&2; exit 1; }
pass() { printf 'ok - %s\n' "$1"; }

# A preview must not create user configuration or invoke installation phases.
mkdir -p "$work/preview"
HOME="$work/preview" "$ROOT/bootstrap.sh" --dry-run --with-projects --skip-build >/dev/null
[[ -z "$(find "$work/preview" -mindepth 1 -print -quit)" ]] || fail 'preview modifies home'
pass 'bootstrap preview leaves home untouched'

home="$work/home"
mkdir -p "$home/.config/i3" "$home/.local/bin" "$home/.t3/userdata"
printf 'original shell configuration\n' >"$home/.bashrc"
printf 'independently managed karaoke launcher\n' >"$home/.local/bin/karaoke-workflow"
ln -s "$ROOT/dotfiles/i3/ROFWorkflow.sh" "$home/.config/i3/ROFWorkflow.sh"
ln -s "$ROOT/dotfiles/t3/keybindings.json" "$home/.t3/userdata/keybindings.json"
ln -s "$ROOT/dotfiles/i3/monitor-layout.sh" "$home/.config/i3/monitor-layout.sh"
HOME="$home" "$ROOT/install-config.sh" --no-dconf >/dev/null
backup="$(find "$home/.config-backups" -name .bashrc -print -quit)"
[[ -n "$backup" ]] && [[ "$(cat "$backup")" == 'original shell configuration' ]] || fail 'original shell configuration lost'
[[ "$(readlink -f "$home/.bashrc")" == "$ROOT/dotfiles/bashrc" ]] || fail 'shell config not applied'
[[ ! -L "$home/.config/i3/ROFWorkflow.sh" && ! -L "$home/.config/i3/monitor-layout.sh" && ! -L "$home/.t3/userdata/keybindings.json" ]] || fail 'retired managed links remain'
[[ "$(cat "$home/.local/bin/karaoke-workflow")" == 'independently managed karaoke launcher' ]] || fail 'unmanaged launcher changed'
pass 'configuration replacement preserves originals and retires only owned links'

[[ "$(readlink -f "$home/.config/mcp/mcp.json")" == "$ROOT/dotfiles/mcp/mcp.json" ]] || fail 'Blender MCP config not linked'
[[ "$(readlink -f "$home/.local/bin/playwright-cli")" == "$ROOT/dotfiles/local-bin/playwright-cli" ]] || fail 'playwright-cli not linked'
cmp "$ROOT/dotfiles/omp/config.yml" "$home/.omp/agent/config.yml" || fail 'OMP config not copied'
grep -qx "Exec=$home/.local/bin/chrome-clean-link %U" "$home/.local/share/applications/chrome-clean-link.desktop" || fail 'link launcher path not set'
grep -qx "Exec=$home/.local/bin/office-open" "$home/.local/share/applications/office.desktop" || fail 'office launcher path not set'
[[ "$(readlink -f "$home/.local/bin/office-open")" == "$ROOT/dotfiles/local-bin/office-open" ]] || fail 'office-open not linked'
if command -v xdg-mime >/dev/null 2>&1; then
    grep -q 'x-scheme-handler/https=chrome-clean-link.desktop' "$home/.config/mimeapps.list" || fail 'link handler not set as default'
fi
printf 'my omp settings\n' >"$home/.omp/agent/config.yml"
HOME="$home" "$ROOT/install-config.sh" --no-dconf >/dev/null
[[ "$(cat "$home/.omp/agent/config.yml")" == 'my omp settings' ]] || fail 'existing OMP config replaced'
pass 'new links, link handler and OMP config apply without replacing OMP settings'

# The bspwm rice links its tracked files, and every rice renders and names a recorded wallpaper.
grep -qx 'xsetroot -cursor_name left_ptr' "$ROOT/dotfiles/bspwm/bspwmrc" || fail 'bspwm background cursor not initialized'
[[ "$(readlink -f "$home/.config/bspwm/bspwmrc")" == "$ROOT/dotfiles/bspwm/bspwmrc" ]] || fail 'bspwmrc not linked'
[[ "$(readlink -f "$home/.config/rice/bin")" == "$ROOT/dotfiles/rice/bin" ]] || fail 'rice scripts not linked'
for env in "$ROOT"/dotfiles/rice/themes/*/theme.env; do
    theme="$(basename "$(dirname "$env")")"
    [[ "$(readlink -f "$home/.config/rice/themes/$theme/theme.env")" == "$env" ]] || fail "rice $theme not linked"
    wallpaper="$(. "$env"; printf '%s' "$RICE_WALLPAPER")"
    grep -q "^$theme	$wallpaper	https://" "$ROOT/manifests/wallpapers.tsv" || fail "rice $theme default wallpaper not recorded"
    if command -v envsubst >/dev/null 2>&1; then
        mkdir -p "$home/.config/rice/current"
        printf '%s\n' "$theme" >"$home/.config/rice/current/name"
        HOME="$home" "$home/.config/rice/bin/rice-theme" --render || fail "rice $theme does not render"
        ! grep -q '\${RICE_' "$home/.config/rice/current/picom.conf" "$home/.config/rice/current/kitty/kitty.conf" "$home/.config/rice/current/kitty/colors.conf" || fail "rice $theme leaves placeholders"
        ! grep -Eq '[{;] opacity = 0\.' "$home/.config/rice/current/picom.conf" || fail "rice $theme makes windows translucent"
        grep -Fq "{ match = \"window_type = 'normal' && !(class_g ~= '(?i)kitty|terminal|alacritty|wezterm|xterm|urxvt|konsole|tilix|foot')\"; blur-background = false; }" "$home/.config/rice/current/picom.conf" || fail "rice $theme blurs behind ordinary apps"
    fi
done
while IFS=$'\t' read -r theme _; do
    [[ "$theme" == \#* ]] || [[ -f "$ROOT/dotfiles/rice/themes/$theme/theme.env" ]] || fail "wallpaper for unknown rice $theme"
done <"$ROOT/manifests/wallpapers.tsv"
pass 'bspwm rice links, renders every rice, and records every default wallpaper'

# The always-on script must reach all three layers, and undo them, without touching this machine.
stubs="$work/stubs" calls="$work/always-on-calls"
mkdir -p "$stubs" "$work/always-on"
for tool in systemctl gsettings sudo; do
    printf '#!/usr/bin/env bash\nprintf "%s %%s\\n" "$*" >>"%s"\n[[ "$*" == list-schemas ]] && printf "org.cinnamon.settings-daemon.plugins.power\\n"\nexit 0\n' "$tool" "$calls" >"$stubs/$tool"
    chmod +x "$stubs/$tool"
done
HOME="$work/always-on" PATH="$stubs:$PATH" "$ROOT/scripts/install-always-on.sh" >/dev/null
cmp "$ROOT/dotfiles/systemd/keep-awake.service" "$work/always-on/.config/systemd/user/keep-awake.service" || fail 'keep-awake unit not installed'
grep -q 'enable --now keep-awake.service' "$calls" || fail 'keep-awake not enabled'
grep -q 'logind.conf.d/50-always-on.conf' "$calls" || fail 'lid setting not installed'
grep -q 'sleep-inactive-battery-type nothing' "$calls" || fail 'Cinnamon sleep not disabled'
HOME="$work/always-on" PATH="$stubs:$PATH" "$ROOT/scripts/install-always-on.sh" --disable >/dev/null
[[ ! -e "$work/always-on/.config/systemd/user/keep-awake.service" ]] || fail 'keep-awake unit not removed'
grep -q 'reset org.cinnamon.settings-daemon.plugins.power sleep-inactive-ac-type' "$calls" || fail 'Cinnamon sleep not restored'
pass 'always-on script applies and undoes all three layers'

# Battery warnings: thresholds fire once each while discharging, re-arm on charge; installer enables the timer.
bat="$work/power/BAT0" bstate="$work/bat-state" nlog="$work/notify-calls"
mkdir -p "$bat" "$stubs"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"%s"\n' "$nlog" >"$stubs/notify-send"; chmod +x "$stubs/notify-send"
# Silent: without a stub every warning above would sound on the real speakers.
printf '#!/usr/bin/env bash\nexit 0\n' >"$stubs/paplay"; chmod +x "$stubs/paplay"
check() { echo "$1" >"$bat/capacity"; echo "$2" >"$bat/status"; BATTERY_SYSFS="$work/power" BATTERY_STATE="$bstate" PATH="$stubs:$PATH" "$ROOT/dotfiles/local-bin/battery-warn"; }
rm -f "$nlog"; check 40 Discharging; [[ ! -s "$nlog" ]] || fail 'battery-warn warned at 40%'
check 15 Discharging; check 14 Discharging; [[ $(grep -c 'Battery' "$nlog") == 1 ]] || fail 'battery-warn 15% not exactly once'
check 10 Discharging; [[ $(grep -c 'Battery' "$nlog") == 2 ]] || fail 'battery-warn 10% missing'
check 5 Discharging; check 4 Discharging; [[ $(grep -c 'NOW' "$nlog") == 2 ]] || fail 'battery-warn does not repeat at 5%'
check 12 Charging; check 14 Discharging; [[ $(grep -c 'Battery' "$nlog") == 5 ]] || fail 'battery-warn not re-armed after charging'
# Charged while suspended (never seen charging), and a passing Unknown: warns again / stays quiet.
check 60 Discharging; check 14 Discharging; [[ $(grep -c 'Battery' "$nlog") == 6 ]] || fail 'battery-warn not re-armed after an unseen charge'
check 14 Unknown; check 14 Discharging; [[ $(grep -c 'Battery' "$nlog") == 6 ]] || fail 'battery-warn re-armed on Unknown'
# A notification that fails is retried.
check 60 Charging
printf '#!/usr/bin/env bash\nexit 1\n' >"$stubs/notify-fail"; cp "$stubs/notify-send" "$stubs/notify-ok"; cp "$stubs/notify-fail" "$stubs/notify-send"; chmod +x "$stubs/notify-send"
check 14 Discharging; cp "$stubs/notify-ok" "$stubs/notify-send"; check 14 Discharging
[[ $(grep -c 'Battery' "$nlog") == 7 ]] || fail 'battery-warn did not retry a failed notification'
# Two batteries count as one charge: an empty one beside a full one is not an emergency.
mkdir -p "$work/power/BAT1"; echo 90 >"$work/power/BAT1/capacity"; echo Unknown >"$work/power/BAT1/status"
check 3 Discharging; [[ $(grep -c 'Battery' "$nlog") == 7 ]] || fail 'battery-warn ignored the second battery'
rm -rf "$work/power/BAT1"
HOME="$work/always-on" PATH="$stubs:$PATH" "$ROOT/scripts/install-battery-warn.sh" >/dev/null
cmp "$ROOT/dotfiles/systemd/battery-warn.timer" "$work/always-on/.config/systemd/user/battery-warn.timer" || fail 'battery-warn timer not installed'
grep -q 'enable --now battery-warn.timer' "$calls" || fail 'battery-warn timer not enabled'
HOME="$work/always-on" PATH="$stubs:$PATH" "$ROOT/scripts/install-battery-warn.sh" --disable >/dev/null
[[ ! -e "$work/always-on/.config/systemd/user/battery-warn.timer" ]] || fail 'battery-warn timer not removed'
pass 'battery-warn thresholds, re-arm and installer'

# The audio script must touch only the group, GRUB drop-in and governor unit, and undo them.
calls="$work/audio-calls"
for tool in sudo; do
    printf '#!/usr/bin/env bash\nprintf "%s %%s\\n" "$*" >>"%s"\n[[ "$1" == cmp ]] && exit 1\nexit 0\n' "$tool" "$calls" >"$stubs/$tool"
    chmod +x "$stubs/$tool"
done
PATH="$stubs:$PATH" "$ROOT/scripts/install-audio.sh" >/dev/null
grep -q 'sudo usermod -aG pipewire' "$calls" || fail 'pipewire group not added'
grep -q 'grub.d/60-low-latency-audio.cfg' "$calls" && grep -q 'sudo update-grub' "$calls" || fail 'GRUB drop-in not installed'
grep -q 'sudo systemctl enable --now cpu-performance.service' "$calls" || fail 'performance governor not enabled'
PATH="$stubs:$PATH" "$ROOT/scripts/install-audio.sh" --disable >/dev/null
grep -q 'sudo gpasswd -d' "$calls" && grep -q 'disable --now cpu-performance.service' "$calls" || fail 'audio settings not undone'
cmdline="$(GRUB_CMDLINE_LINUX_DEFAULT='quiet splash threadirqs' sh -c '. "$1"; printf %s "$GRUB_CMDLINE_LINUX_DEFAULT"' _ "$ROOT/dotfiles/audio/60-low-latency-audio.cfg")"
[[ "$cmdline" == 'quiet splash threadirqs preempt=full' ]] || fail "GRUB drop-in produced: $cmdline"
pass 'audio script applies and undoes the low-latency layers'

# The earlyoom script must install the recorded settings, restart the service, and undo it.
calls="$work/earlyoom-calls"
printf '#!/usr/bin/env bash\nprintf "sudo %%s\\n" "$*" >>"%s"\n[[ "$1" == cmp ]] && exit 1\n[[ "$1" == test ]] && exit 0\nexit 0\n' "$calls" >"$stubs/sudo"
chmod +x "$stubs/sudo"
PATH="$stubs:$PATH" "$ROOT/scripts/install-earlyoom.sh" >/dev/null
grep -q "sudo install -D -m 0644 $ROOT/dotfiles/earlyoom/earlyoom /etc/default/earlyoom" "$calls" || fail 'earlyoom settings not installed'
grep -q 'sudo systemctl restart earlyoom.service' "$calls" || fail 'earlyoom not restarted'
PATH="$stubs:$PATH" "$ROOT/scripts/install-earlyoom.sh" --disable >/dev/null
grep -q 'sudo systemctl disable --now earlyoom.service' "$calls" || fail 'earlyoom not disabled'
args="$(sh -c '. "$1"; printf %s "$EARLYOOM_ARGS"' _ "$ROOT/dotfiles/earlyoom/earlyoom")"
[[ "$args" == "-r 3600 -m 8 -s 10 --prefer (^|/)(chrome|chromium|chrome_crashpad)$ --avoid (^|/)(init|systemd|Xorg|X|sshd|pi|claude|agent-office|agent-office-pt|new-agent-office|gnome-shell|cinnamon|i3|kitty|dockerd|containerd|tailscaled)$" ]] || fail "earlyoom args: $args"
[[ "$args" != *"'"* && "$args" != *'"'* ]] || fail 'earlyoom args carry quotes systemd would pass literally'
pass 'earlyoom script installs the recorded settings and undoes them'

# Machine setup runs only the matching model's scripts; the X230 fingerprint script needs its reader.
calls="$work/machine-calls"
for tool in sudo lsusb; do
    printf '#!/usr/bin/env bash\nprintf "%s %%s\\n" "$*" >>"%s"\nexit 0\n' "$tool" "$calls" >"$stubs/$tool"
    chmod +x "$stubs/$tool"
done
MACHINE_PRODUCT='Other Box' PATH="$stubs:$PATH" "$ROOT/scripts/install-machine.sh" >/dev/null
[[ ! -e "$calls" ]] || fail 'machine setup ran on another model'
MACHINE_PRODUCT='ThinkPad X230' PATH="$stubs:$PATH" "$ROOT/scripts/install-machine.sh" >/dev/null
grep -q 'lsusb -d 147e:2020' "$calls" || fail 'fingerprint reader not checked'
grep -q 'sudo pam-auth-update --package --enable fingwit' "$calls" || fail 'Fingwit PAM profile not enabled'
MACHINE_PRODUCT='ThinkPad X230' PATH="$stubs:$PATH" "$ROOT/scripts/install-machine.sh" --disable >/dev/null
grep -q 'sudo pam-auth-update --package --disable fingwit' "$calls" || fail 'fingerprint authentication not undone'
printf '#!/usr/bin/env bash\nexit 1\n' >"$stubs/lsusb"
: >"$calls"
MACHINE_PRODUCT='ThinkPad X230' PATH="$stubs:$PATH" "$ROOT/scripts/install-machine.sh" >/dev/null
! grep -q 'sudo' "$calls" || fail 'fingerprint setup ran without its reader'
pass 'machine setup applies and undoes X230 fingerprint sudo only on that model with its reader'

before="$(find "$home/.config-backups" -type f -o -type l | sort)"
HOME="$home" "$ROOT/install-config.sh" --no-dconf >/dev/null
after="$(find "$home/.config-backups" -type f -o -type l | sort)"
[[ "$before" == "$after" ]] || fail 'repeat application makes new backups'
pass 'repeat configuration application is idempotent'

# Interactive shells must retain the caller-selected project directory.
mkdir -p "$home/dev/csoundfreak" "$work/project"
(cd "$work/project" && HOME="$home" PWD_REPORT="$work/pwd" bash --noprofile --rcfile "$ROOT/dotfiles/bashrc" -ic 'pwd > "$PWD_REPORT"' >/dev/null 2>&1)
[[ "$(cat "$work/pwd")" == "$work/project" ]] || fail 'interactive shell changes project directory'
pass 'interactive shell preserves project directory'

if command -v i3 >/dev/null 2>&1; then
    parser_output="$(i3 -C -c "$ROOT/dotfiles/i3/config" 2>&1)" || fail 'i3 configuration rejected'
    [[ "$parser_output" != *'ERROR: CONFIG:'* ]] || fail 'i3 configuration rejected'
    pass 'i3 accepts configuration'
fi
python3 "$ROOT/tests/test-browser-launcher.py"
bash "$ROOT/tests/test-skills.sh"
printf 'All workstation behavior checks passed.\n'
