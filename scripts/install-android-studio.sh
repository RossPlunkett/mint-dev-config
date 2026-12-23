#!/usr/bin/env bash
set -euo pipefail

# Android Studio, the current stable one from Google's own page, into ~/.local/opt/android-studio. Bootstrap runs it on a
# computer with a screen (--skip-android-studio leaves it out): it is 1.6 GB. Run again to update it. Its first start asks to accept Google's
# licences and downloads the SDK.
#   install-android-studio.sh [<archive already downloaded>]     the file is checked against Google's checksum either way
page_url="${ANDROID_STUDIO_PAGE:-https://developer.android.com/studio}"
opt="$HOME/.local/opt"
page="$(curl -fsSL --retry 3 "$page_url")" || { printf 'Android Studio: Google'"'"'s page does not answer. Is there internet?\n' >&2; exit 1; }
url="$(grep -oE 'https://[^" ]*/ide-zips/[^" ]*-linux\.tar\.gz' <<<"$page" | head -1 || true)"
name="${url##*/}"
# The table has the file's name, its size and then its SHA-256.
sum="$(tr '<>' '\n\n' <<<"$page" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//' | awk -v n="$name" 'n != "" && $0 == n {near=1} near && !told && /^[0-9a-f]{64}$/ {print; told=1}')"
[[ -n "$url" && -n "$sum" ]] || { printf 'Android Studio: Google'"'"'s page looks different now; get it by hand from %s\n' "$page_url" >&2; exit 1; }
version="$(basename "$(dirname "$url")")"
if [[ "$(cat "$opt/android-studio/.installed" 2>/dev/null)" == "$version" ]]; then printf 'ok      Android Studio %s\n' "$version"; exit 0; fi

mkdir -p "$opt"
archive="${1:-}"
if [[ -z "$archive" ]]; then
    archive="$opt/$name"
    printf 'Downloading Android Studio %s (1.6 GB)...\n' "$version"
    curl -fL --retry 5 -C - -o "$archive" "$url"
fi
printf '%s  %s\n' "$sum" "$archive" | sha256sum --check --quiet || { printf 'Android Studio: %s is not what Google published; delete it and run this again.\n' "$archive" >&2; exit 1; }
new="$(mktemp -d "$opt/.android-studio.XXXXXX")"
trap 'rm -rf "$new"' EXIT
tar -xzf "$archive" -C "$new"
printf '%s\n' "$version" >"$new/android-studio/.installed"
rm -rf "$opt/android-studio"
mv "$new/android-studio" "$opt/android-studio"
[[ -n "${1:-}" ]] || rm -f "$archive"
start="$opt/android-studio/bin/studio"; [[ -x "$start" ]] || start="$opt/android-studio/bin/studio.sh"
mkdir -p "$HOME/.local/bin" "$HOME/.local/share/applications"
ln -sfn "$start" "$HOME/.local/bin/android-studio"
cat >"$HOME/.local/share/applications/android-studio.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Android Studio
Exec=$start %f
Icon=$opt/android-studio/bin/studio.svg
Categories=Development;IDE;
StartupWMClass=jetbrains-studio
DESKTOP
printf 'Android Studio %s is installed. Start it with android-studio, or from the menu.\n' "$version"
