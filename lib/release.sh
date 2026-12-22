#!/usr/bin/env bash

# The Linux Mint releases this repository sets up, each with the Ubuntu release it is built on. This is the only list:
# bootstrap refuses every other release, and the APT repositories take their codename from here.
supported_releases='22.3 noble
27 resolute'

supported_names() { cut -d' ' -f1 <<<"$supported_releases" | paste -sd, | sed 's/,/ and /'; }

# This machine's Mint release, or nothing where it isn't Mint.
mint_release() {
    local info="${MINT_INFO:-/etc/linuxmint/info}"
    [[ ! -r "$info" ]] || sed -n 's/^RELEASE=//p' "$info"
}

# The Ubuntu codename under this machine's Mint; fails, saying why, on a release that isn't supported.
ubuntu_base() {
    local release base
    release="$(mint_release)"
    base="$(awk -v release="$release" '$1 "" == release { print $2 }' <<<"$supported_releases")"
    if [[ -z "$base" ]]; then
        printf 'This bootstrap supports Linux Mint %s only; this machine has %s.\n' "$(supported_names)" "${release:-no Linux Mint}" >&2
        printf 'Not supported: other Mint releases, LMDE, and Ubuntu itself.\n' >&2
        return 1
    fi
    printf '%s\n' "$base"
}
