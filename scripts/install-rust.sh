#!/usr/bin/env bash
set -euo pipefail

# Rust for a machine that builds with it (rofserver2): the stable toolchain by rustup, a fast linker, the test runner, and
# what common server crates need. Not part of bootstrap. Run again to update it.
#   --laravel   also Laravel for Rust's own command and a PostgreSQL on this machine for it (its default database)
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -q build-essential clang lld mold pkg-config libssl-dev protobuf-compiler sqlite3 libsqlite3-dev >/dev/null
export CARGO_HOME="${CARGO_HOME:-$HOME/.cargo}" RUSTUP_HOME="${RUSTUP_HOME:-$HOME/.rustup}"
if [[ -x "$CARGO_HOME/bin/rustup" ]]; then
    "$CARGO_HOME/bin/rustup" update stable
else
    installer="$(mktemp)"; trap 'rm -f "$installer"' EXIT
    curl --proto '=https' --tlsv1.2 -fsSL --retry 3 https://sh.rustup.rs -o "$installer"
    sh "$installer" -y --no-modify-path --default-toolchain stable --profile default
fi
"$CARGO_HOME/bin/rustup" component add rust-analyzer rust-src clippy rustfmt

# Agents and the office have ~/.local/bin on their PATH, and not ~/.cargo/bin. A proxy goes by the name it is called by.
mkdir -p "$HOME/.local/bin"
for tool in cargo cargo-clippy cargo-fmt clippy-driver rust-analyzer rust-gdb rustc rustdoc rustfmt rustup; do
    [[ ! -e "$CARGO_HOME/bin/$tool" ]] || ln -sfn "$CARGO_HOME/bin/$tool" "$HOME/.local/bin/$tool"
done

# Small machines: link with mold, and keep only line numbers of a debug build, which saves most of its memory and disk.
if [[ ! -e "$CARGO_HOME/config.toml" ]]; then
    cat >"$CARGO_HOME/config.toml" <<'TOML'
# Written by mint-dev-config's scripts/install-rust.sh; yours to change.
[target.x86_64-unknown-linux-gnu]
linker = "clang"
rustflags = ["-C", "link-arg=-fuse-ld=mold"]

[profile.dev]
debug = "line-tables-only"
TOML
fi

# Prebuilt: building it takes a small machine many minutes.
if ! command -v cargo-nextest >/dev/null && [[ "$(uname -m)" == x86_64 ]]; then
    curl -fsSL --retry 3 https://get.nexte.st/latest/linux | tar -xz -C "$CARGO_HOME/bin" cargo-nextest
    ln -sfn "$CARGO_HOME/bin/cargo-nextest" "$HOME/.local/bin/cargo-nextest"
fi
if [[ "${1:-}" == --laravel ]]; then
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -q postgresql postgresql-client redis-server >/dev/null
    # A database user named as this one, who may make databases: no password is needed on this machine itself.
    sudo -u postgres psql -tAc "SELECT 1 FROM pg_roles WHERE rolname='$(id -un)'" | grep -q 1 || sudo -u postgres createuser --createdb "$(id -un)"
    curl -fsSL --retry 3 https://laravel.com/install.sh | LARAVEL_CLI_NO_MODIFY_PATH=1 sh
    ln -sfn "$HOME/.laravel/bin/laravel" "$HOME/.local/bin/laravel"
    "$HOME/.laravel/bin/laravel" --version || true
fi
printf '%s, %s\n' "$("$CARGO_HOME/bin/rustc" --version)" "$("$CARGO_HOME/bin/cargo" --version)"
