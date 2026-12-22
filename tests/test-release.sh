#!/usr/bin/env bash
# Which Mint releases bootstrap accepts, and which repositories and packages each of them gets. Nothing is installed:
# sudo and curl are stubs, and the release file is this test's own.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
fail() { printf 'not ok - %s\n' "$1" >&2; exit 1; }
pass() { printf 'ok - %s\n' "$1"; }
export MINT_INFO="$work/info"
source "$ROOT/lib/release.sh"

base_of() { printf 'RELEASE=%s\nCODENAME=x\n' "$1" >"$MINT_INFO"; ubuntu_base 2>"$work/said"; }
[[ "$(base_of 22.3)" == noble ]] || fail 'Mint 22.3 not taken as Ubuntu noble'
[[ "$(base_of 27)" == resolute ]] || fail 'Mint 27 not taken as Ubuntu resolute'
# 7 is LMDE's own numbering; the rest are near misses.
for other in 22 22.2 2203 27.1 7 ''; do
    ! base_of "$other" >/dev/null || fail "Mint '$other' accepted"
    grep -q '22\.3 and 27 only' "$work/said" || fail "refusal of '$other' does not name the supported releases"
done
rm "$MINT_INFO"
! ubuntu_base >/dev/null 2>"$work/said" && grep -q 'no Linux Mint' "$work/said" || fail 'a machine without Mint accepted'
pass 'Mint 22.3 and 27 are accepted, and every other release is refused by name'

# A refused machine is refused before anything runs. The stubs record, and touch nothing.
mkdir -p "$work/bin" "$work/home"
printf '#!/usr/bin/env bash\nprintf "sudo %%s\\n" "$*" >>"%s/calls"\n[[ "$1" != tee ]] || cat >>"%s/written"\n' "$work" "$work" >"$work/bin/sudo"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "${@: -1}" | tee -a "%s/fetched"\n' "$work" >"$work/bin/curl"
chmod +x "$work/bin/sudo" "$work/bin/curl"
printf 'RELEASE=27.1\n' >"$MINT_INFO"
! HOME="$work/home" PATH="$work/bin:$PATH" "$ROOT/bootstrap.sh" >/dev/null 2>&1 || fail 'bootstrap ran on an unsupported release'
[[ ! -e "$work/calls" && ! -e "$work/fetched" && -z "$(find "$work/home" -mindepth 1 -print -quit)" ]] || fail 'bootstrap changed an unsupported machine'
pass 'bootstrap refuses an unsupported release before it changes anything'

# The APT half, on each release: its own codename in every repository that has one, and the whole package list.
manifest_items() { sed -e 's/[[:space:]]*#.*$//' -e '/^[[:space:]]*$/d' "$1"; }
source "$ROOT/lib/install.sh"
for release in '22.3 noble resolute' '27 resolute noble'; do
    read -r mint codename other <<<"$release"
    printf 'RELEASE=%s\n' "$mint" >"$MINT_INFO"
    rm -f "$work/calls" "$work/written" "$work/fetched"
    (USER=tester PATH="$work/bin:$PATH" install_apt_packages) >/dev/null || fail "APT phase fails on Mint $mint"
    grep -Eq "^deb .*download\.docker\.com/linux/ubuntu $codename stable$" "$work/written" || fail "Docker repository not $codename on Mint $mint"
    for file in noarmor.gpg tailscale-keyring.list; do
        grep -qx "https://pkgs.tailscale.com/stable/ubuntu/$codename.$file" "$work/fetched" || fail "Tailscale $file not $codename on Mint $mint"
    done
    grep -Eq '^deb .*dl\.google\.com/linux/chrome/deb/ stable main$' "$work/written" || fail "Chrome repository missing on Mint $mint"
    ! grep -hq "$other" "$work/written" "$work/fetched" || fail "Mint $mint gets a $other repository"
    [[ "$(sed -n 's/^sudo DEBIAN_FRONTEND=noninteractive apt-get install -y //p' "$work/calls" | tr ' ' '\n')" == "$(manifest_items "$ROOT/manifests/apt.txt")" ]] || fail "package list differs from the manifest on Mint $mint"
    ! grep -qx 'sudo apt-get install -y curl' "$work/calls" || fail "curl installed again on Mint $mint, which has it"
done
pass 'each release gets its own repositories, and the whole package list'

# A fresh Mint 27 has no curl (22.3's desktop brings it): the APT phase installs it before it fetches the first key.
mkdir "$work/bare"
for tool in bash dpkg sed awk cut paste cat tee tr cp; do ln -s "$(command -v "$tool")" "$work/bare/$tool"; done
printf '#!/usr/bin/env bash\nprintf "sudo %%s\\n" "$*" >>"%s/calls"\n[[ "$*" != "apt-get install -y curl" ]] || cp "%s/bin/curl" "%s/bare/curl"\n[[ "$1" != tee ]] || cat >>"%s/written"\n[[ "$1" != gpg ]] || cat >/dev/null\n' "$work" "$work" "$work" "$work" >"$work/bare/sudo"
chmod +x "$work/bare/sudo"
printf 'RELEASE=27\n' >"$MINT_INFO"
rm -f "$work/calls" "$work/written" "$work/fetched"
# Its own bash, since `set -e` does not apply inside a command followed by ||.
USER=tester PATH="$work/bare" ROOT="$ROOT" bash -euo pipefail -c "$(declare -f manifest_items)"'
    . "$ROOT/lib/release.sh"; . "$ROOT/lib/install.sh"; install_apt_packages' >/dev/null 2>&1 || fail 'APT phase fails on a Mint 27 without curl'
installed="$(grep -m1 -n -x 'sudo apt-get install -y curl' "$work/calls" | cut -d: -f1)"
first_key="$(grep -m1 -n '^sudo tee ' "$work/calls" | cut -d: -f1)"
[[ -n "$installed" && -n "$first_key" ]] && ((installed < first_key)) || fail 'curl not installed before the first key is fetched'
pass 'a machine without curl gets it before the repositories are set up'
