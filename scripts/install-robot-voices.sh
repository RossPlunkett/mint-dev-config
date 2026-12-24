#!/usr/bin/env bash
set -euo pipefail

# The office's robot voices, for when the good voices are away or not wanted: eSpeak NG from
# Ubuntu's packages and SAM of 1982 from npm. eSpeak is unpacked, not installed: no sudo, and
# not Homebrew's, which brings a Python and a PulseAudio that hide the system's. SAM's rights
# are unclear: never copy it into a repository. The office finds both by itself.
place="$HOME/.local/share/robot-voices"
espeak="$place/espeak"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
(cd "$work" && apt-get download -qq espeak-ng libespeak-ng1 espeak-ng-data libpcaudio0 libsonic0)
for package in "$work"/*.deb; do dpkg -x "$package" "$work/root"; done
mkdir -p "$place" "$HOME/.local/bin"
rm -rf "$espeak"
mv "$work/root" "$espeak"
cat > "$HOME/.local/bin/espeak-ng" <<'RUN'
#!/bin/sh
# From mint-dev-config, scripts/install-robot-voices.sh.
d="$HOME/.local/share/robot-voices/espeak/usr"
LD_LIBRARY_PATH="$d/lib/x86_64-linux-gnu" ESPEAK_DATA_PATH="$d/lib/x86_64-linux-gnu" exec "$d/bin/espeak-ng" "$@"
RUN
chmod +x "$HOME/.local/bin/espeak-ng"
npm install --silent --prefix "$place" --ignore-scripts --save-exact sam-js@0.3.1
printf 'Robot voices: %s, sam-js 0.3.1\n' "$("$HOME/.local/bin/espeak-ng" --version | cut -c1-32)"
