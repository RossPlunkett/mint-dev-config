#!/usr/bin/env bash
set -euo pipefail

# The machine that programs the ESP32, on the command line alone: arduino-cli with Espressif's boards and the libraries we
# use. No window program and no sudo. Not part of bootstrap. Run again to repair or update it.
#   arduino-cli compile --fqbn esp32:esp32:esp32 <folder>; arduino-cli upload -p /dev/ttyUSB0 --fqbn esp32:esp32:esp32 <folder>
#   --idf [v6.1.1]   also ESP-IDF, Espressif's own tools without Arduino: idf.py, esptool. All of it is in ~/esp and ~/.espressif
boards=esp32:esp32@4.0.0
libraries=(Bounce2@2.71.0)
export PATH="/home/linuxbrew/.linuxbrew/bin:$PATH"
command -v arduino-cli >/dev/null || brew install arduino-cli
[[ -e "$HOME/.arduino15/arduino-cli.yaml" ]] || arduino-cli config init >/dev/null
index=https://espressif.github.io/arduino-esp32/package_esp32_index.json
arduino-cli config get board_manager.additional_urls | grep -qF "$index" || arduino-cli config add board_manager.additional_urls "$index"
arduino-cli core update-index >/dev/null
arduino-cli core install "$boards"
arduino-cli lib update-index >/dev/null
arduino-cli lib install "${libraries[@]}"
id -nG | grep -qw dialout || printf 'To reach a board: sudo usermod -aG dialout %s, then sign in again\n' "$(id -un)"
[[ "${1:-}" == --idf ]] || exit 0

version="${2:-v6.1.1}"
chips=esp32,esp32s3,esp32c3,esp32c6
[[ "$version" =~ ^v[0-9]+(\.[0-9]+)+$ ]] || { printf 'Not a version: %s\n' "$version" >&2; exit 2; }
for tool in git cmake ninja python3; do
    command -v "$tool" >/dev/null || { printf '%s is missing: run ./bootstrap.sh first\n' "$tool" >&2; exit 1; }
done

folder="$HOME/esp/esp-idf-$version"
mkdir -p "$HOME/esp" "$HOME/.local/bin"
if [[ ! -d "$folder" ]]; then
    # Beside it first: a download that broke off is never taken for the whole.
    rm -rf "$folder.new"
    git clone -q -b "$version" --depth 1 --recurse-submodules --shallow-submodules --jobs 4 https://github.com/espressif/esp-idf.git "$folder.new"
    mv "$folder.new" "$folder"
fi
"$folder/install.sh" "$chips"
ln -sfn "$folder" "$HOME/esp/esp-idf"

# Its tools need an environment of their own, which has no place in every shell. This gives it to one command:
# `idf.py build`, `esptool flash-id`, or `esp-idf <any command>`.
cat >"$HOME/.local/bin/esp-idf" <<'SH'
#!/usr/bin/env bash
# Written by mint-dev-config's scripts/install-esp32.sh.
name="$(basename "$0")"
[[ "$name" == esp-idf ]] || set -- "$name" "$@"
[[ $# -gt 0 ]] || { echo 'esp-idf <command>: runs it with the ESP32 tools, e.g. esp-idf idf.py --version' >&2; exit 2; }
said="$(mktemp)"
# shellcheck disable=SC1091
. "$HOME/esp/esp-idf/export.sh" >"$said" 2>&1 || { cat "$said" >&2; rm -f "$said"; exit 1; }
rm -f "$said"
# The real one, never this file again.
PATH="$(printf %s "$PATH" | tr : '\n' | grep -vxF "$HOME/.local/bin" | paste -sd:):$HOME/.local/bin"
exec "$@"
SH
chmod +x "$HOME/.local/bin/esp-idf"
for tool in idf.py esptool; do ln -sfn esp-idf "$HOME/.local/bin/$tool"; done

"$HOME/.local/bin/idf.py" --version
