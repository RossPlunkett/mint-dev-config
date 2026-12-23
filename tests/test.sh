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
mkdir -p "$home/.ssh" && printf 'Host mine\n    User me\n' >"$home/.ssh/config"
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
[[ "$(stat -c %a "$home/.ssh/mint-dev-config.conf")" == 600 && "$(grep -c '^Include mint-dev-config' "$home/.ssh/config")" == 1 ]] || fail 'ssh setting for tailnet machines missing, repeated or open to others'
head -1 "$home/.ssh/config" | grep -qx 'Host mine' || fail 'own ssh config not kept first'
pass 'new links, link handler and OMP config apply without replacing OMP settings'

# The bspwm rice links its tracked files, and every rice renders and names a recorded wallpaper.
grep -qx 'xsetroot -cursor_name left_ptr' "$ROOT/dotfiles/bspwm/bspwmrc" || fail 'bspwm background cursor not initialized'
grep -Fq '"$polkit" &' "$ROOT/dotfiles/bspwm/bspwmrc" && grep -qx policykit-1-gnome "$ROOT/manifests/apt.txt" || fail 'bspwm has no password window for programs that need root'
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

# The always-on script must reach every layer, and undo them, without touching this machine.
stubs="$work/stubs" calls="$work/always-on-calls"
mkdir -p "$stubs" "$work/always-on"
for tool in systemctl gsettings sudo; do
    printf '#!/usr/bin/env bash\nprintf "%s %%s\\n" "$*" >>"%s"\n[[ "$*" == list-schemas ]] && printf "org.cinnamon.settings-daemon.plugins.power\\norg.cinnamon.desktop.screensaver\\norg.cinnamon.desktop.session\\n"\nexit 0\n' "$tool" "$calls" >"$stubs/$tool"
    chmod +x "$stubs/$tool"
done
DISPLAY= HOME="$work/always-on" PATH="$stubs:$PATH" "$ROOT/scripts/install-always-on.sh" >/dev/null
cmp "$ROOT/dotfiles/systemd/keep-awake.service" "$work/always-on/.config/systemd/user/keep-awake.service" || fail 'keep-awake unit not installed'
grep -q 'enable --now keep-awake.service' "$calls" || fail 'keep-awake not enabled'
grep -q 'logind.conf.d/50-always-on.conf' "$calls" || fail 'lid setting not installed'
grep -q 'sleep-inactive-battery-type nothing' "$calls" || fail 'Cinnamon sleep not disabled'
grep -q 'screensaver lock-enabled false' "$calls" && grep -q 'desktop.session idle-delay 0' "$calls" || fail 'Cinnamon locking not disabled'
DISPLAY= HOME="$work/always-on" PATH="$stubs:$PATH" "$ROOT/scripts/install-always-on.sh" --disable >/dev/null
[[ ! -e "$work/always-on/.config/systemd/user/keep-awake.service" ]] || fail 'keep-awake unit not removed'
grep -q 'reset org.cinnamon.settings-daemon.plugins.power sleep-inactive-ac-type' "$calls" || fail 'Cinnamon sleep not restored'
[[ -e "$work/always-on/.config/mint-dev-config/allow-idle" ]] || fail 'X session locking not restored'
pass 'always-on script applies and undoes every layer'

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
# A machine without a battery, or with an empty bay: no warning and no timer.
before_none=$(grep -c 'Battery' "$nlog")
mkdir -p "$work/no-power/AC"
BATTERY_SYSFS="$work/no-power" BATTERY_STATE="$work/no-bat-state" PATH="$stubs:$PATH" "$ROOT/dotfiles/local-bin/battery-warn" || fail 'battery-warn fails without a battery'
echo 0 >"$bat/present"; check 0 Discharging; rm "$bat/present"
[[ $(grep -c 'Battery' "$nlog") == "$before_none" ]] || fail 'battery-warn warned without a battery'
HOME="$work/always-on" BATTERY_SYSFS="$work/no-power" PATH="$stubs:$PATH" "$ROOT/scripts/install-battery-warn.sh" >/dev/null
[[ ! -e "$work/always-on/.config/systemd/user/battery-warn.timer" ]] || fail 'battery-warn timer installed without a battery'
HOME="$work/always-on" BATTERY_SYSFS="$work/power" PATH="$stubs:$PATH" "$ROOT/scripts/install-battery-warn.sh" >/dev/null
cmp "$ROOT/dotfiles/systemd/battery-warn.timer" "$work/always-on/.config/systemd/user/battery-warn.timer" || fail 'battery-warn timer not installed'
grep -q 'enable --now battery-warn.timer' "$calls" || fail 'battery-warn timer not enabled'
HOME="$work/always-on" PATH="$stubs:$PATH" "$ROOT/scripts/install-battery-warn.sh" --disable >/dev/null
[[ ! -e "$work/always-on/.config/systemd/user/battery-warn.timer" ]] || fail 'battery-warn timer not removed'
pass 'battery-warn thresholds, re-arm and installer'

# The audio script must touch only the group and GRUB drop-in, undo them, and take the old full-speed unit away.
# sudo is a stand-in: it changes files below $work and only notes every other call.
calls="$work/audio-calls" audio_stubs="$work/audio-stubs" unit="$work/cpu-performance.service" cpu="$work/cpu"
mkdir -p "$audio_stubs"
cat >"$audio_stubs/sudo" <<'SH'
#!/usr/bin/env bash
printf 'sudo %s\n' "$*" >>"$AUDIO_CALLS"
case "$1" in
    cmp) exit 1 ;;
    tee|rm) [[ "${!#}" != "$AUDIO_WORK"/* ]] || exec "$@" ;;
    systemctl) [[ "$2 $DAEMON" != 'restart hands-back' ]] || printf 'powersave\n' | tee "$CPU_SYSFS"/cpu*/cpufreq/scaling_governor >/dev/null ;;
esac
exit 0
SH
printf '#!/usr/bin/env bash\n[[ "$DAEMON" != off ]]\n' >"$audio_stubs/systemctl"
printf '#!/usr/bin/env bash\nexit 1\n' >"$audio_stubs/tailscale"
chmod +x "$audio_stubs"/*
# audio <power daemon: off, on or hands-back> [mode]
audio() {
    : >"$calls"
    DAEMON="$1" AUDIO_CALLS="$calls" AUDIO_WORK="$work" AUDIO_GOVERNOR_UNIT="$unit" CPU_SYSFS="$cpu" PATH="$audio_stubs:$PATH" \
        "$ROOT/scripts/install-audio.sh" "${@:2}" >"$work/audio-said" || fail "install-audio.sh $* fails"
    [[ -z "$(sed 's/cpu-performance\.service//g' "$calls" | grep -E 'performance|powerprofilesctl')" ]] || fail 'audio script asks for full speed'
    ! grep -Eq 'install .*cpu-performance|enable .*cpu-performance' "$calls" || fail 'audio script installs the full-speed unit'
}
# old_machine <driver> <governors on offer>: two cores at full speed, with the unit.
old_machine() {
    local core
    : >"$unit"
    for core in 0 1; do
        mkdir -p "$cpu/cpu$core/cpufreq"
        printf '%s\n' "$1" >"$cpu/cpu$core/cpufreq/scaling_driver"
        printf '%s\n' "$2" >"$cpu/cpu$core/cpufreq/scaling_available_governors"
        printf 'performance\n' >"$cpu/cpu$core/cpufreq/scaling_governor"
    done
}
governors() { cat "$cpu"/cpu*/cpufreq/scaling_governor | paste -sd' '; }

old_machine intel_pstate 'performance powersave'; rm "$unit"
for mode in --enable --disable; do
    audio on "$mode"
    ! grep -Eq 'sudo systemctl|sudo tee|cpu-performance' "$calls" && [[ "$(governors)" == 'performance performance' ]] || fail "$mode touches the CPU of a machine without the unit"
done
audio on
grep -q 'sudo usermod -aG pipewire' "$calls" || fail 'pipewire group not added'
grep -q 'grub.d/60-low-latency-audio.cfg' "$calls" && grep -q 'sudo update-grub' "$calls" || fail 'GRUB drop-in not installed'
for mode in --enable --disable; do
    old_machine intel_pstate 'performance powersave'
    audio off "$mode"
    [[ "$(grep -E 'systemctl|rm .*cpu-performance' "$calls")" == "sudo systemctl disable --now cpu-performance.service
sudo rm -f $unit
sudo systemctl daemon-reload" && ! -e "$unit" ]] || fail "$mode does not remove the full-speed unit"
    [[ "$(governors)" == 'powersave powersave' ]] || fail "$mode leaves the CPU at full speed"
done
grep -q 'sudo gpasswd -d' "$calls" && grep -q 'sudo rm -f /etc/default/grub.d/60-low-latency-audio.cfg' "$calls" || fail 'audio settings not undone'
# The power daemon goes first; only what it leaves at full speed is written.
old_machine intel_pstate 'performance powersave'; audio hands-back
grep -q 'sudo systemctl restart power-profiles-daemon.service' "$calls" && ! grep -q 'sudo tee' "$calls" && [[ "$(governors)" == 'powersave powersave' ]] || fail 'governor not left to the power daemon'
old_machine amd-pstate-epp 'performance powersave'; audio on
grep -q 'sudo systemctl restart power-profiles-daemon.service' "$calls" && [[ "$(governors)" == 'powersave powersave' ]] || fail 'governor stays when the power daemon does not help'
# Elsewhere "powersave" is the slowest speed: schedutil, or wait for the restart.
old_machine intel_cpufreq 'performance schedutil powersave'; printf 'ondemand\n' >"$cpu/cpu1/cpufreq/scaling_governor"; audio off
[[ "$(governors)" == 'schedutil ondemand' ]] || fail 'schedutil not chosen, or a core not at full speed changed'
! grep -q 'until the next restart' "$work/audio-said" || fail 'asks for a restart that is not needed'
old_machine acpi-cpufreq 'performance powersave'; audio off
! grep -q 'sudo tee' "$calls" && grep -q 'until the next restart' "$work/audio-said" || fail 'a machine without a fitting governor is not left until the restart'
# The doctor names the unit while it is there, and no longer asks for a governor.
examine() { DAEMON=off AUDIO_GOVERNOR_UNIT="$unit" HOME="$home" PATH="$audio_stubs:$PATH" timeout -k 5s 60s "$ROOT/doctor.sh" 2>&1 || true; }
: >"$unit"; examine >"$work/doctor-said"
grep -q '^info cpu-performance.service .*scripts/install-audio.sh' "$work/doctor-said" || fail 'doctor does not name the full-speed unit'
rm "$unit"; examine >"$work/doctor-said"
grep -q 'pw-jack' "$work/doctor-said" && ! grep -Eqi 'cpu-performance|governor' "$work/doctor-said" || fail 'doctor still asks for a governor'
cmdline="$(GRUB_CMDLINE_LINUX_DEFAULT='quiet splash threadirqs' sh -c '. "$1"; printf %s "$GRUB_CMDLINE_LINUX_DEFAULT"' _ "$ROOT/dotfiles/audio/60-low-latency-audio.cfg")"
[[ "$cmdline" == 'quiet splash threadirqs preempt=full' ]] || fail "GRUB drop-in produced: $cmdline"
pass 'audio script applies and undoes the low-latency layers'

# Builds step back: the installer leaves what was there before, and quiet-run is the command itself, run once.
# Here too sudo changes files below $work only; systemd-run runs what follows "--", or refuses.
calls="$work/quiet-calls" quiet_home="$work/quiet-home" quiet_stubs="$work/quiet-stubs" delegate="$work/etc/user@.service.d/delegate.conf"
mkdir -p "$quiet_stubs" "$quiet_home/.local/bin" "$quiet_home/.config/systemd/user" "$work/etc"
cat >"$quiet_stubs/sudo" <<'SH'
#!/usr/bin/env bash
printf 'sudo %s\n' "$*" >>"$QUIET_CALLS"
[[ "$1" == systemctl || "${!#}" != "$QUIET_WORK"/* ]] || exec "$@"
SH
printf '#!/usr/bin/env bash\nprintf "systemctl %%s\\n" "$*" >>"$QUIET_CALLS"\n' >"$quiet_stubs/systemctl"
cat >"$quiet_stubs/systemd-run" <<'SH'
#!/usr/bin/env bash
printf 'systemd-run %s\n' "$*" >>"$QUIET_CALLS"
[[ "$SYSTEMD" == on ]] || { echo 'Failed to connect to bus'; exit 1; }
while [[ "$1" != -- ]]; do shift; done
shift; exec "$@"
SH
chmod +x "$quiet_stubs"/*
export QUIET_CALLS="$calls" QUIET_WORK="$work"
background() { : >"$calls"; HOME="$quiet_home" USER_DELEGATE_CONF="$delegate" PATH="$quiet_stubs:$PATH" "$ROOT/scripts/install-background.sh" "$@" >/dev/null || fail "install-background.sh $* fails"; }
everything() { (cd "$work" && find quiet-home etc \( -type f -printf '%p ' -exec cat {} \; \) -o -printf '%p %l\n' | sort); }
printf '[Slice]\nCPUWeight=70\n' >"$quiet_home/.config/systemd/user/background.slice"
untouched="$(everything)"
# The first time from another checkout: its link is no file of the person's own.
ln -s "$ROOT" "$work/other-checkout"
ROOT="$work/other-checkout" background --enable; background --enable; background --enable
cmp "$ROOT/dotfiles/systemd/background.slice" "$quiet_home/.config/systemd/user/background.slice" || fail 'background.slice not installed'
[[ "$(readlink -f "$quiet_home/.local/bin/quiet-run")" == "$ROOT/dotfiles/local-bin/quiet-run" ]] || fail 'quiet-run not linked'
cmp "$ROOT/dotfiles/systemd/user-delegate.conf" "$delegate" || fail 'disk weight not handed down'
[[ "$(cat "$calls")" == 'systemctl --user daemon-reload' ]] || fail 'a second run asks for rights'
background --disable
[[ "$(everything)" == "$untouched" ]] || fail 'install-background.sh --disable does not leave what was there before'
background --disable
! grep -q sudo "$calls" || fail 'disabling twice asks for rights'
background --enable

quiet="$quiet_home/.local/bin/quiet-run" was="$(nice)"
ten=$((was > 10 ? was : 10))
for SYSTEMD in on off; do
    export SYSTEMD
    quietly() { PATH="$quiet_stubs:$PATH" "$quiet" "$@"; }
    code=0; quietly false || code=$?
    [[ "$code" == 1 ]] || fail "quiet-run false gives $code (systemd $SYSTEMD)"
    code=0; quietly "$work/no-such-command" 2>/dev/null || code=$?
    [[ "$code" == 127 ]] || fail "quiet-run gives $code for a missing command (systemd $SYSTEMD)"
    rm -f "$work/runs"
    code=0; quietly sh -c 'echo run >>"$1"; exit 7' _ "$work/runs" || code=$?
    [[ "$code" == 7 && "$(cat "$work/runs")" == run ]] || fail "a command that fails does not run exactly once (systemd $SYSTEMD)"
    [[ "$(quietly printf '<%s>' 'a  b' "it's \"so\"" '' '${HOME} $1 *' -- 2>&1)" == "<a  b><it's \"so\"><><\${HOME} \$1 *><-->" ]] || fail "arguments do not arrive whole, or something else is said (systemd $SYSTEMD)"
    [[ "$(quietly nice)" == "$ten" && "$(quietly "$quiet" nice)" == "$ten" ]] || fail "quiet-run is not at nice 10 (systemd $SYSTEMD)"
    # The same process, so a signal reaches the command itself.
    PATH="$quiet_stubs:$PATH" "$quiet" sh -c 'echo $$' >"$work/pid" &
    started=$!; wait "$started"
    [[ "$(cat "$work/pid")" == "$started" ]] || fail "quiet-run stays between the terminal and the command (systemd $SYSTEMD)"
done
SYSTEMD=on; : >"$calls"; quietly true
[[ "$(tail -n 1 "$calls")" == 'systemd-run --user --scope --slice=background.slice '*' -- nice -n '*' -- true' ]] || fail 'quiet-run does not use the slice'
code=0; quietly 2>/dev/null || code=$?
[[ "$code" == 2 ]] || fail 'quiet-run without a command does not say how to use it'
mkdir "$work/no-systemd"
for tool in bash nice; do ln -s "$(type -P "$tool")" "$work/no-systemd/$tool"; done
[[ "$(PATH="$work/no-systemd" "$quiet" nice 2>&1)" == "$ten" ]] || fail 'quiet-run needs systemd'

# Typed in a terminal, a build goes through it; in a script, or with "command", it does not.
for tool in cmake ninja make cargo; do
    printf '#!/usr/bin/env bash\nprintf "%%s %%s <%%s>\\n" "${0##*/}" "$(nice)" "$*"\n' >"$quiet_home/.local/bin/$tool"
    chmod +x "$quiet_home/.local/bin/$tool"
done
# Not the caller's PATH: it may hold a quiet-run that is really installed.
typed() { HOME="$quiet_home" SAID="$work/typed" PATH="$quiet_stubs:/usr/bin:/bin" bash --noprofile --rcfile "$ROOT/dotfiles/bashrc" -ic "{ $1; } >\"\$SAID\"" >/dev/null 2>&1 || true; cat "$work/typed"; }
[[ "$(typed 'cmake "a  b"; ninja; make; cargo')" == "cmake $ten <a  b>
ninja $ten <>
make $ten <>
cargo $ten <>" ]] || fail 'a build typed in a terminal does not step back'
[[ "$(typed 'command make; bash -c "type -t cmake ninja make cargo"; type -t npm || true')" != *function* && "$(typed 'command make; bash -c make')" == "make $was <>
make $was <>" ]] || fail 'a script, npm or "command make" is changed'

# The doctor: the slice, and whether disk weight arrives.
cgroup="$work/cgroup" user_group="$work/cgroup/user.slice/user-$UID.slice/user@$UID.service"
mkdir -p "$user_group"
examine_background() { CGROUP_ROOT="$cgroup" DAEMON=off HOME="$quiet_home" PATH="$audio_stubs:$PATH" timeout -k 5s 60s "$ROOT/doctor.sh" >"$work/doctor-said" 2>&1 || true; }
printf 'cpu memory pids\n' >"$user_group/cgroup.controllers"; examine_background
grep -q '^ok   builds step back' "$work/doctor-said" && grep -q '^info disk weight does not reach' "$work/doctor-said" || fail 'doctor does not show the slice, or claims disk weight'
printf 'cpuset cpu io memory pids\n' >"$user_group/cgroup.controllers"; printf '8:0 enable=1 ctrl=auto\n' >"$cgroup/io.cost.qos"
background --disable; examine_background
grep -q '^MISS builds that step back' "$work/doctor-said" && grep -q '^ok   disk weight reaches' "$work/doctor-said" || fail 'doctor does not miss the slice, or disk weight'
# A terminal that was open before --disable still builds.
[[ "$(typed 'make')" == "make $was <>" ]] || fail 'without quiet-run a build does not run as before'
unset QUIET_CALLS QUIET_WORK SYSTEMD
pass 'builds step back for the sound, unchanged otherwise, and the installer undoes itself'

# ssh takes Tailscale for a machine that answers there, and leaves every other host alone.
tail_stub="$work/tail-stub"; mkdir -p "$tail_stub"
printf '#!/bin/sh\n[ "$1" = ip ] && [ "$3" = laptop ] || [ "$1" = ping ]\n' >"$tail_stub/tailscale"; chmod +x "$tail_stub/tailscale"
through() { PATH="$tail_stub:$PATH" ssh -F "$ROOT/dotfiles/ssh/tailnet.conf" -G "$1" 2>/dev/null | grep -c '^proxycommand tailscale nc ' || true; }
[[ "$(through laptop)$(through github.com)" == 10 ]] || fail 'ssh by short name does not follow the tailnet'
pass 'ssh reaches a tailnet machine over Tailscale and other hosts as before'

# Tailscale's own name for a machine counts, not what a machine calls itself; another tailnet's machine and a stranger get nothing.
cat >"$tail_stub/tailscale" <<'SH'
#!/bin/sh
echo '{"MagicDNSSuffix":"tail1.ts.net","Peer":{"a":{"HostName":"x","DNSName":"laptop.tail1.ts.net.","TailscaleIPs":["100.1.1.1"],"sshHostKeys":["ssh-ed25519 AAAAgood"]},
"b":{"HostName":"laptop","DNSName":"other.tail1.ts.net.","sshHostKeys":["ssh-ed25519 AAAAself"]},"c":{"HostName":"laptop","DNSName":"laptop.tail2.ts.net.","sshHostKeys":["ssh-ed25519 AAAAshared"]}}}'
SH
keys() { PATH="$tail_stub:$PATH" "$ROOT/dotfiles/local-bin/tailnet-host-keys" "$1"; }
[[ "$(keys laptop)" == 'laptop ssh-ed25519 AAAAgood' && "$(keys 100.1.1.1)" == '100.1.1.1 ssh-ed25519 AAAAgood' && -z "$(keys github.com)$(keys '')" ]] || fail 'host keys do not come from the tailnet'
printf '#!/bin/sh\nexit 1\n' >"$tail_stub/tailscale"; [[ -z "$(keys laptop 2>&1)" ]] || fail 'tailnet-host-keys is loud without Tailscale'
# ssh refuses a command whose path only becomes whole by its %d.
[[ "$(sed -n 's/^ *KnownHostsCommand //p' "$ROOT/dotfiles/ssh/tailnet.conf")" == '/usr/bin/python3 %d/.local/bin/tailnet-host-keys %H' ]] || fail 'the KnownHostsCommand of ssh has no full path'
pass 'ssh knows a machine of the tailnet by the keys Tailscale vouches for'

# With a sign-in in its file, gh never sees the keyring, which waits for ever while nobody is logged in; else it does.
gh_home="$work/gh-home"; mkdir -p "$gh_home/.config/gh" "$gh_home/.local/bin" "$work/gh-real"
printf '#!/bin/sh\nprintf "%%s|%%s|%%s" "$DBUS_SESSION_BUS_ADDRESS" "$GH_PATH" "$*"\n' >"$work/gh-real/gh"; chmod +x "$work/gh-real/gh"
ln -s "$ROOT/dotfiles/local-bin/gh" "$gh_home/.local/bin/gh"
front() { env -u GH_CONFIG_DIR HOME="$gh_home" DBUS_SESSION_BUS_ADDRESS=desk PATH="$gh_home/.local/bin:$work/gh-real:$PATH" gh "$@"; }
printf 'github.com:\n    user: someone\n    git_protocol: https\n' >"$gh_home/.config/gh/hosts.yml"
[[ "$(front api 'a b')" == "desk|$gh_home/.local/bin/gh|api a b" ]] || fail 'gh lost the keyring that holds its sign-in'
for held in 'oauth_token: x' 'access_token: x'; do
    printf 'github.com:\n    users:\n        someone:\n            %s\n' "$held" >"$gh_home/.config/gh/hosts.yml"
    [[ "$(front api)" == "unix:path=/nonexistent|$gh_home/.local/bin/gh|api" ]] || fail 'gh asks the keyring although its sign-in is in its file'
done
pass 'gh works while nobody is logged in'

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

# Dictation: one key starts, the same key types the tidied words; the tidier's bad days leave your own.
talk="$work/talk"
mkdir -p "$talk/bin" "$talk/run" "$talk/home"
# Named by its own shebang, as the real one is by its binary: voice-type checks who it stops.
printf '#!/bin/bash\nfor f in "$@"; do :; done; echo sound >"$f"; trap "exit 0" TERM; while :; do sleep 0.05; done\n' >"$talk/bin/pw-record"
printf '#!/usr/bin/env bash\nurl="${@: -1}"; echo "${url##*/}" >>"%s/asked"\n[[ "$*" == */health* ]] || echo "{\\"text\\": \\"um please run the tests\\"}"\n' "$talk" >"$talk/bin/curl"
printf '#!/usr/bin/env bash\ncat >/dev/null; printf %%s "$TIDIED"\n' >"$talk/bin/claude"
printf '#!/usr/bin/env bash\nif [[ $1 == key ]]; then echo "${@: -1}" >"%s/pressed"; else cat >"%s/typed"; fi\n' "$talk" "$talk" >"$talk/bin/xdotool"
printf '#!/usr/bin/env bash\n' >"$talk/bin/notify-send"
printf '#!/usr/bin/env bash\necho "${1##*-}" >>"%s/played"\n' "$talk" >"$talk/bin/paplay"
chmod +x "$talk"/bin/*
voice_type() { HOME="$talk/home" XDG_RUNTIME_DIR="$talk/run" PATH="$talk/bin:$PATH" "$ROOT/dotfiles/local-bin/voice-type" "$@"; }
TIDIED='Please run the tests.' voice_type; sleep 0.3
TIDIED='Please run the tests.' voice_type
[[ "$(cat "$talk/typed")" == 'Please run the tests.' ]] || fail 'dictation not tidied and typed'
[[ "$(xargs <"$talk/asked")" == 'health wake transcribe' ]] || fail "the model is not woken as you begin: $(xargs <"$talk/asked")"
[[ ! -e "$talk/run/voice-type/said.wav" ]] || fail 'recording kept'
for bad in '' 'Sure! I ran all of the tests for you and every one of them passed without any trouble at all.'; do
    [[ "$(TIDIED="$bad" voice_type tidy <<<'um please run the tests')" == 'um please run the tests' ]] || fail 'a bad tidy replaced your words'
done
rm "$talk/typed"; voice_type; sleep 0.3; voice_type cancel
[[ ! -e "$talk/typed" && ! -e "$talk/run/voice-type/pid" ]] || fail 'cancelled dictation typed'
# From here on "tapped" stays: the mark by which whoever speaks knows of a tap. It is no recording.
sleep 0.2; [[ "$(tail -1 "$talk/asked")" == done ]] || fail 'the model is kept for words that were dropped'
TIDIED='Run the tests now.' voice_type start; sleep 0.3; TIDIED='Run the tests now.' voice_type start; TIDIED='Run the tests now.' voice_type stop
[[ "$(cat "$talk/typed")" == 'Run the tests now.' && -z "$(ls -I tapped "$talk/run/voice-type")" ]] || fail 'a held key does not type, or a recording was kept'
TIDIED=$'Run the tests.\n\nThen tell me.' voice_type start; sleep 0.3; TIDIED=$'Run the tests.\n\nThen tell me.' voice_type stop
[[ "$(cat "$talk/typed")" == 'Run the tests. Then tell me.' ]] || fail 'a line break was typed, which sends what was said'
[[ ! -e "$talk/pressed" ]] || fail 'Enter pressed without being asked to'
voice_type start; sleep 0.3; voice_type send
[[ -s "$talk/typed" && "$(cat "$talk/pressed" 2>/dev/null)" == Return ]] || fail 'send does not type and press Enter'
[[ ! -e "$talk/played" ]] || fail 'a held key made a sound'
voice_type start; sleep 0.3; voice_type free; sleep 0.2; voice_type stop; sleep 0.2
[[ "$(xargs <"$talk/played")" == 'on.wav off.wav' && -z "$(ls -I tapped "$talk/run/voice-type")" ]] || fail 'two taps do not sound when it listens and when it ends'
rm "$talk/typed"; voice_type stop; [[ ! -e "$talk/typed" ]] || fail 'letting go without a recording typed'
# A transcriber that fails once, as one that restarts does, doesn't lose what you said.
cp "$talk/bin/curl" "$talk/curl"
printf '#!/usr/bin/env bash\nif [[ "$*" == */transcribe* && ! -e "%s/failed" ]]; then : >"%s/failed"; exit 22; fi\nexec "%s/curl" "$@"\n' "$talk" "$talk" "$talk" >"$talk/bin/curl"
TIDIED='Please run the tests.' voice_type start; sleep 0.3; TIDIED='Please run the tests.' voice_type stop || true
[[ -e "$talk/failed" && "$(cat "$talk/typed" 2>/dev/null)" == 'Please run the tests.' ]] || fail 'a transcriber that failed once lost the words'
cp "$talk/curl" "$talk/bin/curl"
pass 'dictation types tidied words, keeps no recording, and can be dropped'

# Project clones start on dev where the repository has one, else on its default branch.
clones="$work/clones"
mkdir -p "$clones/root/manifests" "$clones/home"
for repo in with-dev without-dev; do
    git init -q -b main "$clones/$repo"
    git -C "$clones/$repo" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
done
git -C "$clones/with-dev" branch dev
git -C "$clones/without-dev" branch feature/dev
printf 'ross\ta\t%s\ndev\tb\t%s\n' "$clones/with-dev" "$clones/without-dev" >"$clones/root/manifests/repositories.tsv"
HOME="$clones/home" ROOT="$clones/root" bash -euo pipefail -c '. "$1"; clone_projects' _ "$ROOT/lib/install.sh" >/dev/null 2>&1
[[ "$(git -C "$clones/home/dev/ross-o-fone/a" branch --show-current)" == dev ]] || fail 'dev branch not checked out'
[[ "$(git -C "$clones/home/dev/b" branch --show-current)" == main ]] || fail 'repository without dev not on main'
pass 'project clones prefer dev and fall back to main'

if command -v i3 >/dev/null 2>&1; then
    parser_output="$(i3 -C -c "$ROOT/dotfiles/i3/config" 2>&1)" || fail 'i3 configuration rejected'
    [[ "$parser_output" != *'ERROR: CONFIG:'* ]] || fail 'i3 configuration rejected'
    pass 'i3 accepts configuration'
fi
python3 "$ROOT/tests/test-browser-launcher.py"
bash "$ROOT/tests/test-skills.sh"
bash "$ROOT/tests/test-kick.sh"
bash "$ROOT/tests/test-number-pad.sh"
bash "$ROOT/tests/test-agent-office.sh"
bash "$ROOT/tests/test-tailscale.sh"
bash "$ROOT/tests/test-clip.sh"
bash "$ROOT/tests/test-bell.sh"
bash "$ROOT/tests/test-voice-type.sh"
bash "$ROOT/tests/test-setup.sh"
bash "$ROOT/tests/test-new-machine.sh"
python3 "$ROOT/tests/test-listen-server.py"
bash "$ROOT/tests/test-voice-key.sh"
bash "$ROOT/tests/test-android-studio.sh"
bash "$ROOT/tests/test-release.sh"
printf 'All workstation behavior checks passed.\n'
