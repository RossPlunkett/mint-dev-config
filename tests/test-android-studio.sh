#!/usr/bin/env bash
set -euo pipefail
# install-android-studio.sh against a stand-in of Google's page: it checks what it got, installs, updates and says when it can't.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail() { printf 'not ok - %s\n' "$1" >&2; exit 1; }
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
make() { # version
    mkdir -p "$work/ide-zips/$1" "$work/src/android-studio/bin"
    printf '#!/bin/sh\necho %s\n' "$1" >"$work/src/android-studio/bin/studio"; chmod +x "$work/src/android-studio/bin/studio"
    tar -czf "$work/ide-zips/$1/android-studio-x-linux.tar.gz" -C "$work/src" android-studio
    sum="$(sha256sum "$work/ide-zips/$1/android-studio-x-linux.tar.gz" | cut -d' ' -f1)"
    printf '<a href="https://example.test/ide-zips/%s/android-studio-x-linux.tar.gz">get</a><td>%064d</td><button>\n  android-studio-x-linux.tar.gz\n</button><td>1.6 GB</td><td>%s</td>' "$1" 0 "${2:-$sum}" >"$work/page"
    # Google's page goes on for long after what is needed: reading must not stop at the first hit and fail by it.
    head -c 3000000 /dev/zero | tr '\0' 'x' | fold -w 200 >>"$work/page"
}
mkdir -p "$work/bin" "$work/home"
cat >"$work/bin/curl" <<STUB
#!/usr/bin/env bash
for a; do last=\$a; done
if [[ \$last == file:page ]]; then cat "$work/page"; exit; fi
while ((\$#)); do [[ \$1 == -o ]] && out=\$2; shift; done
cp "$work/\${last#https://example.test/}" "\$out"
STUB
chmod +x "$work/bin/curl"
run() { HOME="$work/home" PATH="$work/bin:$PATH" ANDROID_STUDIO_PAGE=file:page "$ROOT/scripts/install-android-studio.sh" "$@"; }
make 1.0; run >/dev/null; [[ "$("$work/home/.local/bin/android-studio")" == 1.0 ]] || fail 'not installed'
[[ "$(run)" == ok* && -z "$(ls "$work/home/.local/opt" | grep tar)" ]] || fail 'installed twice, or the download was kept'
make 2.0; run >/dev/null; [[ "$("$work/home/.local/bin/android-studio")" == 2.0 ]] || fail 'not updated'
make 3.0 "$(printf '%064d' 1)"; ! run >/dev/null 2>&1 || fail 'took a file that is not what was published'
[[ "$("$work/home/.local/bin/android-studio")" == 2.0 ]] || fail 'a bad download harmed what was there'
make 4.0; run "$work/ide-zips/4.0/android-studio-x-linux.tar.gz" >/dev/null; [[ "$("$work/home/.local/bin/android-studio")" == 4.0 && -e "$work/ide-zips/4.0/android-studio-x-linux.tar.gz" ]] || fail 'a file already here is not taken, or was deleted'
echo changed >"$work/page"; ! run >/dev/null 2>&1 || fail 'said nothing when the page changed'
printf 'ok - Android Studio is checked, installed and updated from Google'"'"'s page\n'
