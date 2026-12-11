#!/usr/bin/env bash
# ==============================================================================
# macOS Development Environment Setup Script
# ==============================================================================
# Description:
#   Automates the setup of a clean macOS development workstation by:
#     1. Ensuring Apple Xcode Command Line Tools are installed
#     2. Installing Homebrew (if missing) and configuring shell environment
#     3. Directly executing 'brew bundle' against the companion Brewfile
#     4. Configuring mise (Node.js, Java, Python, Rust, Android CLI versions from shared/mise.toml)
#     5. Providing post-installation guidance and macOS permission reminders
#
# Usage:
#   ./macos/setup_mac.sh             # Full interactive / automated installation
#   ./macos/setup_mac.sh --check     # Check status of all applications without installing
#   ./macos/setup_mac.sh --dry-run   # Preview actions without executing install commands
#   ./macos/setup_mac.sh --help      # Show help menu
#
# Requirements:
#   - macOS 13+ (Ventura, Sonoma, Sequoia, or later)
#   - Administrator (sudo) privileges for initial Xcode CLI tools / Homebrew setup
#   - Active internet connection
# ==============================================================================

set -eo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BREWFILE="${SCRIPT_DIR}/Brewfile"

# Shared flags, logging, and Homebrew helpers (also provides SHARED_BREWFILE)
# shellcheck source=../shared/lib.sh
source "${SCRIPT_DIR}/../shared/lib.sh"
parse_flags "Brewfile and shared/Brewfile" "$@"

# ------------------------------------------------------------------------------
# Environment & OS Verification
# ------------------------------------------------------------------------------
verify_environment() {
    log_step "Verifying Environment..."

    if [[ "$(uname -s)" != "Darwin" ]]; then
        log_error "This script is designed for macOS (Darwin). Current OS: $(uname -s)"
        exit 1
    fi

    local f
    for f in "$BREWFILE" "$SHARED_BREWFILE" "$SHARED_MISE_CONFIG"; do
        if [[ ! -f "$f" ]]; then
            log_error "Required manifest not found at expected location: $f"
            exit 1
        fi
    done

    local arch
    arch="$(uname -m)"
    local os_version
    os_version="$(sw_vers -productVersion)"
    log_info "Operating System: macOS $os_version ($arch)"

    if [[ "$arch" == "arm64" ]]; then
        HOMEBREW_PREFIX="/opt/homebrew"
    else
        HOMEBREW_PREFIX="/usr/local"
    fi
    log_info "Homebrew Prefix target: $HOMEBREW_PREFIX"
    log_info "Using package manifests: $SHARED_BREWFILE, $BREWFILE"
}

# ------------------------------------------------------------------------------
# Xcode Command Line Tools
# ------------------------------------------------------------------------------
ensure_xcode_tools() {
    log_step "Checking Apple Xcode Command Line Tools..."

    if xcode-select -p &>/dev/null; then
        log_success "Xcode Command Line Tools already installed ($(xcode-select -p))"
    else
        if [[ "$CHECK_ONLY" == "true" ]]; then
            log_warn "Xcode Command Line Tools: NOT INSTALLED"
            return 0
        fi

        log_info "Installing Xcode Command Line Tools..."
        if [[ "$DRY_RUN" == "true" ]]; then
            log_warn "[Dry Run] Would run: xcode-select --install"
        else
            xcode-select --install
            echo "Press any key once the Xcode Command Line Tools GUI installation finishes..."
            read -r -n 1
        fi
    fi
}

# ------------------------------------------------------------------------------
# Homebrew Installation & Setup
# ------------------------------------------------------------------------------
ensure_homebrew() {
    log_step "Checking Homebrew Installation..."

    # Check if brew binary is available in PATH or at the standard location
    if command -v brew &>/dev/null; then
        log_success "Homebrew is available in PATH: $(which brew)"
    elif [[ -x "$HOMEBREW_PREFIX/bin/brew" ]]; then
        log_info "Homebrew found at $HOMEBREW_PREFIX/bin/brew, activating for this session..."
        eval "$("$HOMEBREW_PREFIX/bin/brew" shellenv)"
        log_success "Homebrew activated."
    else
        if [[ "$CHECK_ONLY" == "true" ]]; then
            log_error "Homebrew: NOT INSTALLED"
            return 0
        fi

        log_info "Homebrew not found. Installing via official script..."
        if [[ "$DRY_RUN" == "true" ]]; then
            log_warn "[Dry Run] Would execute Homebrew installation curl script."
        else
            /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
            eval "$("$HOMEBREW_PREFIX/bin/brew" shellenv)"
        fi
    fi

    # Ensure Homebrew is configured in ~/.zprofile / ~/.zshrc
    local shell_rc="$HOME/.zprofile"
    [[ ! -f "$shell_rc" && -f "$HOME/.zshrc" ]] && shell_rc="$HOME/.zshrc"
    persist_brew_shellenv "$HOMEBREW_PREFIX/bin/brew" "$shell_rc"

    # Update Homebrew indices
    if [[ "$CHECK_ONLY" != "true" && "$DRY_RUN" != "true" ]]; then
        log_info "Updating Homebrew metadata..."
        brew update --quiet || true
    fi
}

# ------------------------------------------------------------------------------
# Audit Brewfile Packages (For --check and --dry-run)
# ------------------------------------------------------------------------------
audit_brewfile_packages() {
    log_step "Auditing packages defined in Brewfile..."

    echo -e "\n  ${COLOR_BOLD}CLI Tools & Formulae:${COLOR_RESET}"
    audit_brew_formulae "$SHARED_BREWFILE" "$BREWFILE"

    local installed_casks
    installed_casks="$(brew list --cask 2>/dev/null || true)"
    local current_comment=""
    local current_category="General"

    echo -e "\n  ${COLOR_BOLD}GUI Applications & Casks:${COLOR_RESET}"
    current_comment=""
    local printed_category=""

    while IFS= read -r line || [[ -n "$line" ]]; do
        line="$(echo "$line" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
        [[ -z "$line" ]] && continue

        if [[ "$line" =~ ^#[[:space:]]*-+[[:space:]]*(.*)[[:space:]]*-+ ]]; then
            current_category="$(echo "${BASH_REMATCH[1]}" | sed -e 's/^[[:space:]-]*//' -e 's/[[:space:]-]*$//')"
            continue
        elif [[ "$line" =~ ^#[[:space:]]*(.*) ]]; then
            current_comment="${BASH_REMATCH[1]}"
            continue
        fi

        if [[ "$line" =~ ^cask[[:space:]]+\"([^\"]+)\" ]]; then
            local cask="${BASH_REMATCH[1]}"
            local desc="${current_comment:-$cask}"

            if [[ "$current_category" != "$printed_category" ]]; then
                printed_category="$current_category"
                echo -e "\n  ${COLOR_BOLD}[$printed_category]${COLOR_RESET}"
            fi

            local is_installed=false
            if [[ "$cask" == "docker-desktop" ]]; then
                [[ -d "/Applications/Docker.app" ]] && is_installed=true
            elif echo "$installed_casks" | grep -Fxq "$cask"; then
                is_installed=true
            else
                # Check /Applications directory for known app bundles
                case "$cask" in
                    raspberry-pi-imager) [[ -d "/Applications/Raspberry Pi Imager.app" ]] && is_installed=true ;;
                    zed) [[ -d "/Applications/Zed.app" ]] && is_installed=true ;;
                    github) [[ -d "/Applications/GitHub Desktop.app" ]] && is_installed=true ;;
                    ollama-app) [[ -d "/Applications/Ollama.app" ]] && is_installed=true ;;
                    antigravity) [[ -d "/Applications/Antigravity.app" ]] && is_installed=true ;;
                    waterfox) [[ -d "/Applications/Waterfox.app" ]] && is_installed=true ;;
                    ungoogled-chromium) [[ -d "/Applications/Chromium.app" ]] && is_installed=true ;;
                    freecad) [[ -d "/Applications/FreeCAD.app" ]] && is_installed=true ;;
                    solidcraft) [[ -d "/Applications/SolidCraft.app" ]] && is_installed=true ;;
                    autodesk-fusion) [[ -d "/Applications/Autodesk Fusion.app" || -d "$HOME/Applications/Autodesk Fusion.app" ]] && is_installed=true ;;
                    orcaslicer) [[ -d "/Applications/OrcaSlicer.app" ]] && is_installed=true ;;
                    blender) [[ -d "/Applications/Blender.app" ]] && is_installed=true ;;
                    gimp) [[ -d "/Applications/GIMP.app" ]] && is_installed=true ;;
                    inkscape) [[ -d "/Applications/Inkscape.app" ]] && is_installed=true ;;
                    libreoffice) [[ -d "/Applications/LibreOffice.app" ]] && is_installed=true ;;
                    maccy) [[ -d "/Applications/Maccy.app" ]] && is_installed=true ;;
                    scroll-reverser) [[ -d "/Applications/Scroll Reverser.app" ]] && is_installed=true ;;
                    caffeine) [[ -d "/Applications/Caffeine.app" ]] && is_installed=true ;;
                    freelens) [[ -d "/Applications/Freelens.app" ]] && is_installed=true ;;
                    beekeeper-studio) [[ -d "/Applications/Beekeeper Studio.app" ]] && is_installed=true ;;
                    insomnia) [[ -d "/Applications/Insomnia.app" ]] && is_installed=true ;;
                    mgba-app) [[ -d "/Applications/mGBA.app" || -d "$HOME/Applications/mGBA.app" ]] && is_installed=true ;;
                    pcsx2) [[ -d "/Applications/PCSX2.app" || -d "$HOME/Applications/PCSX2.app" ]] && is_installed=true ;;
                    ppsspp-emulator) [[ -d "/Applications/PPSSPPSDL.app" || -d "$HOME/Applications/PPSSPPSDL.app" ]] && is_installed=true ;;
                    *) [[ -d "/Applications/${cask}.app" || -d "$HOME/Applications/${cask}.app" ]] && is_installed=true ;;
                esac
            fi

            if [[ "$is_installed" == "true" ]]; then
                log_success "$cask - $desc (Installed)"
            else
                if [[ "$CHECK_ONLY" == "true" ]]; then
                    log_warn "$cask - $desc (Not installed)"
                elif [[ "$DRY_RUN" == "true" ]]; then
                    log_warn "[Dry Run] Would install cask: $cask ($desc)"
                fi
            fi
            current_comment=""
        fi
    done < "$BREWFILE"
}

# ------------------------------------------------------------------------------
# Clean stale Docker Desktop symlinks before brew bundle
# ------------------------------------------------------------------------------
# If a previous Docker Desktop install left dangling symlinks in /usr/local
# while /Applications/Docker.app is absent, Homebrew's docker-desktop cask
# aborts with "It seems there is already a Binary at ..." and rolls back.
clean_stale_docker_symlinks() {
    [[ -d "/Applications/Docker.app" ]] && return 0

    local stale=()
    local link target
    for link in \
        /usr/local/bin/docker \
        /usr/local/bin/docker-compose \
        /usr/local/bin/docker-credential-desktop \
        /usr/local/bin/docker-credential-osxkeychain \
        /usr/local/bin/kubectl.docker \
        /usr/local/bin/kubectl \
        /usr/local/cli-plugins/docker-compose; do
        if [[ -L "$link" ]]; then
            target="$(readlink "$link" || true)"
            if [[ "$target" == /Applications/Docker.app/* ]]; then
                stale+=("$link")
            fi
        fi
    done

    if [[ ${#stale[@]} -gt 0 ]]; then
        log_info "Removing stale Docker Desktop symlinks: ${stale[*]}"
        sudo rm -f "${stale[@]}"
    fi
}

# ------------------------------------------------------------------------------
# Standalone Emulators (melonDS & Vita3K)
# ------------------------------------------------------------------------------
# melonDS is disabled in homebrew/cask due to macOS Gatekeeper checks, and Vita3K
# has no official Homebrew cask. Both are installed from official release artifacts.
# ------------------------------------------------------------------------------
ensure_standalone_emulators() {
    log_step "Checking Standalone Emulators (melonDS & Vita3K)..."

    local app_dir="/Applications"
    if [[ ! -w "$app_dir" && ! -d "$app_dir" ]]; then
        app_dir="${HOME}/Applications"
        mkdir -p "$app_dir"
    fi

    # --- melonDS ---
    local melonds_installed=false
    if [[ -d "/Applications/melonDS.app" || -d "${HOME}/Applications/melonDS.app" ]]; then
        melonds_installed=true
    fi

    if [[ "$melonds_installed" == "true" ]]; then
        log_success "melonDS - Nintendo DS and DSi emulator (Installed)"
    elif [[ "$CHECK_ONLY" == "true" ]]; then
        log_warn "melonDS - Nintendo DS and DSi emulator (Not installed)"
    elif [[ "$DRY_RUN" == "true" ]]; then
        log_warn "[Dry Run] Would download and install melonDS to ${app_dir}/melonDS.app"
    else
        log_info "Installing melonDS from official GitHub release..."
        local melonds_url
        melonds_url="$(curl -fsSL https://api.github.com/repos/melonDS-emu/melonDS/releases/latest 2>/dev/null | grep -o 'https://[^"]*macOS[^"]*\.zip' | head -n 1 || true)"
        if [[ -z "$melonds_url" ]]; then
            melonds_url="https://github.com/melonDS-emu/melonDS/releases/download/1.1/melonDS-1.1-macOS-universal.zip"
        fi

        local tmp_dir
        tmp_dir="$(mktemp -d /tmp/melonds_install.XXXXXX)"
        if curl -fsSL -o "${tmp_dir}/melonds.zip" "$melonds_url" && unzip -q "${tmp_dir}/melonds.zip" -d "${tmp_dir}"; then
            rm -rf "${app_dir}/melonDS.app"
            cp -R "${tmp_dir}/melonDS.app" "${app_dir}/"
            xattr -cr "${app_dir}/melonDS.app" 2>/dev/null || true
            log_success "melonDS installed to ${app_dir}/melonDS.app"
        else
            log_warn "Failed to install melonDS from ${melonds_url}. Continuing."
        fi
        rm -rf "$tmp_dir"
    fi

    # --- Vita3K ---
    local vita3k_installed=false
    if [[ -d "/Applications/Vita3K.app" || -d "${HOME}/Applications/Vita3K.app" ]]; then
        vita3k_installed=true
    fi

    if [[ "$vita3k_installed" == "true" ]]; then
        log_success "Vita3K - PlayStation Vita emulator (Installed)"
    elif [[ "$CHECK_ONLY" == "true" ]]; then
        log_warn "Vita3K - PlayStation Vita emulator (Not installed)"
    elif [[ "$DRY_RUN" == "true" ]]; then
        log_warn "[Dry Run] Would download and install Vita3K to ${app_dir}/Vita3K.app"
    else
        log_info "Installing Vita3K from official GitHub release..."
        local vita3k_url="https://github.com/Vita3K/Vita3K/releases/download/continuous/macos-arm64-latest.dmg"
        if [[ "$(uname -m)" != "arm64" ]]; then
            vita3k_url="https://github.com/Vita3K/Vita3K/releases/download/continuous/macos-latest.dmg"
        fi

        local tmp_dmg
        tmp_dmg="$(mktemp /tmp/vita3k_install.XXXXXX.dmg)"
        local mount_dir
        mount_dir="$(mktemp -d /tmp/vita3k_mount.XXXXXX)"

        if curl -fsSL -o "$tmp_dmg" "$vita3k_url"; then
            if hdiutil attach -nobrowse -readonly -mountpoint "$mount_dir" "$tmp_dmg" &>/dev/null; then
                rm -rf "${app_dir}/Vita3K.app"
                cp -R "${mount_dir}/Vita3K.app" "${app_dir}/"
                hdiutil detach "$mount_dir" -force &>/dev/null || true
                xattr -cr "${app_dir}/Vita3K.app" 2>/dev/null || true
                log_success "Vita3K installed to ${app_dir}/Vita3K.app"
            else
                log_warn "Failed to mount Vita3K disk image. Continuing."
            fi
        else
            log_warn "Failed to download Vita3K from ${vita3k_url}. Continuing."
        fi
        rm -rf "$mount_dir" "$tmp_dmg"
    fi
}

# ------------------------------------------------------------------------------
# Configure mise (Node.js, Java, Python, Rust, Android CLI versions from shared/mise.toml)
# ------------------------------------------------------------------------------
configure_mise() {
    setup_mise
    add_mise_activation zsh "$HOME/.zshrc"
    add_mise_activation zsh "$HOME/.zprofile" --shims
}

# ------------------------------------------------------------------------------
# Post-Installation Notes & System Permissions
# ------------------------------------------------------------------------------
show_post_install_notes() {
    log_step "macOS Permissions & Configuration Notes"

    cat << 'EOF'
  The following installed utilities require macOS Accessibility or System permissions:
  1. Maccy (Clipboard Manager):
     - Go to: System Settings -> Privacy & Security -> Accessibility
     - Enable: Maccy
  2. Scroll Reverser:
     - Go to: System Settings -> Privacy & Security -> Accessibility
     - Enable: Scroll Reverser

  CLI Tools Quickstart:
  - Runtimes (mise): open a new terminal, then run 'mise ls' to see active versions.
    * Node.js: 'node -v' / 'npm -v'   Java: 'java --version'   Python: 'python --version'
    * Rust: 'rustc --version' / 'cargo --version'   Android CLI: 'android --version'
    * Defaults live in shared/mise.toml; pin per project with 'mise use node@22'
    * Update "latest" runtimes with 'mise upgrade'
  - Docker: Launch Docker.app to initialize the container daemon.
  - Kubernetes: Run 'kubectl version --client' to verify CLI.
    * Enable Kubernetes in Docker Desktop: Settings -> Kubernetes -> Enable Kubernetes
    * Or start a local minikube cluster: run 'minikube start'
    * Launch 'k9s' for real-time cluster dashboard
  - Ollama: Run 'ollama run llama3' to pull and test your first model.
  - Code Search: Run 'rg <pattern>' for blazing-fast recursive code search.
  - Emulators:
    * PCSX2: Requires PS2 BIOS dumped from your console (place in ~/Library/Application Support/PCSX2/bios).
    * Vita3K: Requires PS Vita firmware and font packages (follow initial launch setup prompt).
    * melonDS: Supports DS and DSi BIOS/firmware files for enhanced compatibility.
EOF
}

# ------------------------------------------------------------------------------
# Main Execution Flow
# ------------------------------------------------------------------------------
main() {
    print_banner "macOS Development Environment Setup"

    verify_environment
    ensure_xcode_tools
    ensure_homebrew

    if [[ "$CHECK_ONLY" == "true" ]]; then
        audit_brewfile_packages
        ensure_standalone_emulators
        configure_mise
        echo ""
        log_info "Audit check complete."
    elif [[ "$DRY_RUN" == "true" ]]; then
        audit_brewfile_packages
        ensure_standalone_emulators
        configure_mise
        echo ""
        log_info "Dry-run simulation complete."
    else
        clean_stale_docker_symlinks
        run_brew_bundle "$SHARED_BREWFILE" "$BREWFILE"
        ensure_standalone_emulators
        configure_mise
        show_post_install_notes
        echo ""
        log_success "All macOS applications and development tools configured successfully!"
    fi
}

main "$@"
