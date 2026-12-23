#!/usr/bin/env bash

setup_apt_repositories() {
    local arch codename
    arch="$(dpkg --print-architecture)"
    codename="$(ubuntu_base)"

    # Mint 27 is installed without curl, which fetches the repository keys; 22.3's desktop brings it.
    if ! command -v curl >/dev/null; then
        sudo apt-get update
        sudo apt-get install -y curl
    fi

    sudo install -m 0755 -d /etc/apt/keyrings

    curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo tee /etc/apt/keyrings/docker.asc >/dev/null
    sudo chmod a+r /etc/apt/keyrings/docker.asc
    printf 'deb [arch=%s signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu %s stable\n' "$arch" "$codename" |
        sudo tee /etc/apt/sources.list.d/docker.list >/dev/null

    curl -fsSL https://dl.google.com/linux/linux_signing_key.pub | sudo gpg --dearmor --yes -o /etc/apt/keyrings/google-chrome.gpg
    printf 'deb [arch=%s signed-by=/etc/apt/keyrings/google-chrome.gpg] https://dl.google.com/linux/chrome/deb/ stable main\n' "$arch" |
        sudo tee /etc/apt/sources.list.d/google-chrome.list >/dev/null

    curl -fsSL "https://pkgs.tailscale.com/stable/ubuntu/$codename.noarmor.gpg" |
        sudo tee /usr/share/keyrings/tailscale-archive-keyring.gpg >/dev/null
    curl -fsSL "https://pkgs.tailscale.com/stable/ubuntu/$codename.tailscale-keyring.list" |
        sudo tee /etc/apt/sources.list.d/tailscale.list >/dev/null
}

install_apt_packages() {
    mapfile -t packages < <(manifest_items "$ROOT/manifests/apt.txt")
    setup_apt_repositories
    sudo apt-get update
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "${packages[@]}"
    sudo usermod -aG docker "$USER"
    # The graphics chip for programs without a login at the screen: agents over ssh draw on virtual screens.
    sudo usermod -aG render,video "$USER"
    # new-machine waits for this line, and then gives the packages to the next computer.
    printf 'The APT packages are in.\n'
}

# The recommended NVIDIA driver, where there is an NVIDIA card and no driver yet. One that works, or is installed and
# waits for the restart, is never replaced.
install_nvidia_driver() {
    local card found=''
    for card in "${PCI_DEVICES:-/sys/bus/pci/devices}"/*; do
        # NVIDIA's display devices only: its sound and USB parts are devices of their own.
        [[ "$(cat "$card/vendor" 2>/dev/null)" == 0x10de && "$(cat "$card/class" 2>/dev/null)" == 0x03* ]] && found=1
    done
    [[ -n "$found" ]] || return 0
    ! nvidia-smi >/dev/null 2>&1 || return 0
    if dpkg-query -W -f='${db:Status-Abbrev}\n' 'nvidia-driver-*' 2>/dev/null | grep '^ii' >/dev/null; then
        printf 'An NVIDIA driver is installed and does not run yet: left as it is. Restart the computer.\n'
        return 0
    fi
    { command -v ubuntu-drivers >/dev/null || sudo apt-get install -y ubuntu-drivers-common; } &&
        sudo DEBIAN_FRONTEND=noninteractive ubuntu-drivers install &&
        printf 'The NVIDIA driver is installed. It runs after the restart.\n'
}

# Android Studio where somebody sits in front of it: a computer with a screen connected, which every laptop has.
install_android_studio() {
    if ! grep -qx connected "${DRM_SYSFS:-/sys/class/drm}"/*/status 2>/dev/null; then
        printf 'No screen here, so no Android Studio. To have it all the same: %s/scripts/install-android-studio.sh\n' "$ROOT"
        return 0
    fi
    "$ROOT/scripts/install-android-studio.sh" ||
        printf 'Android Studio is not installed; the rest goes on. Later: %s/scripts/install-android-studio.sh\n' "$ROOT"
}

install_flatpaks() {
    flatpak remote-add --user --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
    while IFS= read -r app; do
        flatpak install --user --noninteractive flathub "$app"
    done < <(manifest_items "$ROOT/manifests/flatpak.txt")
}

install_homebrew() {
    if [[ ! -x /home/linuxbrew/.linuxbrew/bin/brew ]]; then
        NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    fi
    eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
    mapfile -t formulae < <(manifest_items "$ROOT/manifests/brew.txt")
    brew install "${formulae[@]}"
}

install_node_tools() {
    if [[ ! -d "$HOME/.nvm/.git" ]]; then
        git clone https://github.com/nvm-sh/nvm.git "$HOME/.nvm"
    fi
    git -C "$HOME/.nvm" fetch --tags origin
    latest_nvm="$(git -C "$HOME/.nvm" tag --sort=-v:refname | head -1)"
    git -C "$HOME/.nvm" checkout --quiet "$latest_nvm"
    export NVM_DIR="$HOME/.nvm"
    source "$NVM_DIR/nvm.sh"
    nvm install 22
    nvm alias default 22
    nvm use 22
    npm install --global @anthropic-ai/claude-code @railway/cli http-server bun
    "$ROOT/scripts/install-never-ask.sh"
    "$ROOT/scripts/install-pi.sh"
    "$ROOT/scripts/install-agent-tools.sh"
    "$ROOT/scripts/install-playwright.sh"
    "$ROOT/scripts/install-blender-mcp.sh"
}

install_desktop_apps() {
    "$ROOT/scripts/install-blender.sh"
    "$ROOT/scripts/install-drawio.sh"
    "$ROOT/scripts/install-picom.sh"
    "$ROOT/scripts/install-kitty.sh"
}

github_access_ready() {
    command -v gh >/dev/null 2>&1 && gh auth status --hostname github.com >/dev/null 2>&1
}

install_editor_and_skills() {
    if [[ -e "$HOME/.config/nvim" && ! -d "$HOME/.config/nvim/.git" ]]; then
        printf 'Refusing to replace non-Git Neovim config: %s\n' "$HOME/.config/nvim" >&2
        return 1
    fi
    if [[ ! -d "$HOME/.config/nvim/.git" ]]; then
        git clone https://github.com/RossPlunkett/nvim.git "$HOME/.config/nvim"
    elif [[ -n "$(git -C "$HOME/.config/nvim" status --porcelain)" ]]; then
        printf 'Leaving dirty Neovim checkout unchanged.\n'
    else
        git -C "$HOME/.config/nvim" pull --ff-only
    fi

    "$ROOT/scripts/install-skills.sh"
    "$ROOT/scripts/install-fonts.sh"
    "$ROOT/scripts/install-courier-prime.sh"
}

clone_projects() {
    local group directory url destination root dev_ref branch
    while IFS=$'\t' read -r group directory url; do
        [[ "$group" == \#* || -z "$group" ]] && continue
        case "$group" in
            ross) root="$HOME/dev/ross-o-fone" ;;
            dev) root="$HOME/dev" ;;
            *) printf 'Unknown repository group: %s\n' "$group" >&2; return 1 ;;
        esac
        destination="$root/$directory"
        mkdir -p "$root"
        if [[ -d "$destination/.git" ]]; then
            printf 'exists  %s\n' "$destination"
        elif [[ -e "$destination" ]]; then
            printf 'Refusing to replace existing path: %s\n' "$destination" >&2
            return 1
        else
            # Start on dev where the repository has one, else its default branch. Ask
            # first, so a failed lookup stops here instead of silently cloning main.
            dev_ref="$(git ls-remote "$url" refs/heads/dev </dev/null)"
            branch=()
            [[ -z "$dev_ref" ]] || branch=(--branch dev)
            git clone "${branch[@]}" "$url" "$destination" </dev/null
        fi
    done <"$ROOT/manifests/repositories.tsv"
}

build_projects() {
    local workspace="$HOME/dev/ross-o-fone" lock directory
    while IFS= read -r lock; do
        directory="$(dirname "$lock")"
        printf 'npm ci  %s\n' "$directory"
        (cd "$directory" && npm ci)
    done < <(find "$workspace" -maxdepth 4 -name package-lock.json -not -path '*/node_modules/*' -print | sort)

    "$workspace/csoundfreak/builddesktop.sh"

    # Wicked Engine at drift-native's pinned SHA, with the Editor, into ~/workspace/wicked-engine.
    if [[ -x "$workspace/drift-native/native/scripts/wicked-build.sh" ]]; then
        WICKED_JOBS="${WICKED_JOBS:-4}" "$workspace/drift-native/native/scripts/wicked-build.sh" --editor
    fi
}
