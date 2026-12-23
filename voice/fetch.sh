# Sourced by the installers here: downloads with a known content, that go on where they broke off.
# The same file is in mint-dev-config and in new-agent-office (voice/): change both.

# fetch <file> <sha256> <url>: nothing where the file is there already. What arrives waits beside it until it is all there and right.
fetch() {
    local file="$1" sum="$2" url="$3" rc=0
    if [[ -f "$file" ]] && sha256sum -c --quiet - <<<"$sum  $file" >/dev/null 2>&1; then return 0; fi
    mkdir -p "$(dirname "$file")"
    printf 'voice: downloading %s\n' "$(basename "$file")"
    # A line so slow that nothing comes for a minute counts as broken off.
    curl -fL --no-progress-meter --retry 5 --retry-delay 3 --retry-connrefused --connect-timeout 20 --speed-limit 1000 --speed-time 60 -C - -o "$file.part" "$url" || rc=$?
    # All of it came before, and only the check was still to do: there is nothing after its end to ask for.
    if ((rc == 22 || rc == 33)) && [[ -f "$file.part" ]] && sha256sum -c --quiet - <<<"$sum  $file.part" >/dev/null 2>&1; then rc=0; fi
    case "$rc" in
        0) ;;
        5 | 6 | 7 | 18 | 28 | 35 | 52 | 55 | 56 | 92) printf 'voice: no internet, or it broke off. What has arrived of %s is kept: run this again and it goes on from there.\n' "$(basename "$file")" >&2; return 1 ;;
        23) printf 'voice: %s could not be written: is the disk full?\n' "$file" >&2; return 1 ;;
        *) printf 'voice: %s could not be downloaded (curl says %s): %s\n' "$(basename "$file")" "$rc" "$url" >&2; return 1 ;;
    esac
    if ! sha256sum -c --quiet - <<<"$sum  $file.part" >/dev/null 2>&1; then
        rm -f "$file.part"
        printf 'voice: %s is not what it should be, so it was thrown away. Run this again.\n' "$(basename "$file")" >&2
        return 1
    fi
    mv -f "$file.part" "$file"
}

# packages <folder of the virtual environment> <requirements with their sums> [more for uv]
packages() {
    local venv="$1" list="$2" n
    shift 2
    if cmp -s "$list" "$venv/installed.txt"; then return 0; fi
    [[ -x "$venv/bin/python" ]] || uv venv -q "$venv" --python 3.12 || { printf 'voice: Python 3.12 could not be had: is there internet?\n' >&2; return 1; }
    for n in 1 2 3; do
        if UV_HTTP_TIMEOUT="${UV_HTTP_TIMEOUT:-900}" uv pip install -q --python "$venv/bin/python" --require-hashes "$@" -r "$list"; then cp "$list" "$venv/installed.txt"; return 0; fi
        printf 'voice: the download broke off (%s of 3)\n' "$n" >&2
        sleep 3
    done
    printf 'voice: no internet, or it broke off. Run this again: what has arrived is kept.\n' >&2
    return 1
}
