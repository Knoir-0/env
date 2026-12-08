# Dev Environment Setup

Automated scripts and declarative manifests to set up a development workstation across **macOS** and **Linux** (`x86_64` and `arm64`/`aarch64`).

---

## Repository Layout

- **[`shared/Brewfile`](shared/Brewfile)** — Cross-platform CLI formulae installed via Homebrew on **both** macOS and Linux (`mise`, `cmake`, `kubectl`, `minikube`, `helm`, `k9s`, `ripgrep`, `fd`, `bat`).
- **[`shared/mise.toml`](shared/mise.toml)** — Global [`mise`](https://mise.jdx.dev) configuration symlinked to `~/.config/mise/config.toml` on both platforms. Manages language runtimes and CLI tools (`node = "latest"`, `java = "latest"` via Eclipse Temurin, `python = "latest"`, `rust = "latest"` via `rustup`, `android-cli = "latest"`), per-project environment variables, and tasks.
- **[`shared/lib.sh`](shared/lib.sh)** — Shared shell helpers for flag parsing (`--check`, `--dry-run`, `--help`), logging, Homebrew bundle/audit, and `mise` setup.
- **[`macos/setup_mac.sh`](macos/setup_mac.sh)** & **[`macos/Brewfile`](macos/Brewfile)** — macOS setup script and macOS-specific formulae/casks.
- **[`linux/setup_linux.sh`](linux/setup_linux.sh)** & **[`linux/packages.conf`](linux/packages.conf)** — Linux setup script and manifest for distro bootstrap packages, Flathub GUI apps, AppImages, Docker Engine, Ollama, and Zed.

---

## Packaging & Installation Hierarchy

When adding or maintaining packages across platforms, follow this preference order:

- **macOS (`arm64` & `x86_64`)**:
  1. **Homebrew** (`brew` formulae in [`shared/Brewfile`](shared/Brewfile) or [`macos/Brewfile`](macos/Brewfile); `cask` entries in [`macos/Brewfile`](macos/Brewfile))
  2. **Official Release / Installer** (fallback in [`macos/setup_mac.sh`](macos/setup_mac.sh) only when a Homebrew cask is unavailable or disabled upstream, e.g. `melonDS`, `Vita3K`)
- **Linux (`x86_64` & `aarch64`)**:
  1. **Flatpak** (Flathub user installation via `FLATPAK_PACKAGES` in [`linux/packages.conf`](linux/packages.conf))
  2. **AppImage** (official architecture-matched `.AppImage` into `~/Applications` via `APPIMAGE_PACKAGES` in [`linux/packages.conf`](linux/packages.conf))
  3. **Official Installer** (upstream install script or repository in [`linux/setup_linux.sh`](linux/setup_linux.sh), e.g. Docker Engine, Ollama, Zed)
- **Cross-Platform CLI & Runtimes**:
  - **Language runtimes & SDK CLIs**: [`shared/mise.toml`](shared/mise.toml) via `mise`
  - **Shared CLI tools**: [`shared/Brewfile`](shared/Brewfile) via Homebrew (macOS & Linux)

---

## macOS Workstation Setup

The macOS environment is automated using [`macos/setup_mac.sh`](macos/setup_mac.sh), which bootstraps Xcode Command Line Tools and Homebrew, executes `brew bundle` against [`shared/Brewfile`](shared/Brewfile) and [`macos/Brewfile`](macos/Brewfile), and configures `mise`.

### Quickstart

```bash
chmod +x macos/setup_mac.sh
./macos/setup_mac.sh
```

### Script Modes & Flags

- **Audit / Check status** (no changes made):
  ```bash
  ./macos/setup_mac.sh --check
  ```
- **Dry run simulation** (previews actions without installing):
  ```bash
  ./macos/setup_mac.sh --dry-run
  ```
- **Help menu**:
  ```bash
  ./macos/setup_mac.sh --help
  ```

---

## Linux Workstation Setup

The Linux environment is automated using [`linux/setup_linux.sh`](linux/setup_linux.sh), which reads [`linux/packages.conf`](linux/packages.conf) and [`shared/Brewfile`](shared/Brewfile):
1. Installs distro bootstrap packages (`git`, `git-lfs`, `curl`, `flatpak`, FUSE, build tools).
2. Installs GUI apps from Flathub and official AppImages (`Antigravity`, `T3 Code`, `SolidCraft`).
3. Installs Homebrew on Linux (`/home/linuxbrew/.linuxbrew`) and runs `brew bundle` against [`shared/Brewfile`](shared/Brewfile).
4. Installs Docker Engine, Ollama, and Zed using their official installers.
5. Links [`shared/mise.toml`](shared/mise.toml) and installs default runtimes and tools (`node`, `java`, `python`, `rust`, `android-cli`).
6. On Pop!_OS (`ID=pop`), builds and installs [`cosmic-ext-showdesktop`](https://github.com/SamkitJain660/cosmic-ext-showdesktop) for the COSMIC panel/dock.

Supported families: Debian/Ubuntu, Fedora/RHEL, and Arch. Architectures: `x86_64` and `aarch64`.

### Quickstart

```bash
chmod +x linux/setup_linux.sh
./linux/setup_linux.sh
```

### Script Modes & Flags

- **Audit / Check status** (no changes made):
  ```bash
  ./linux/setup_linux.sh --check
  ```
- **Dry run simulation** (previews actions without installing):
  ```bash
  ./linux/setup_linux.sh --dry-run
  ```
- **Help menu**:
  ```bash
  ./linux/setup_linux.sh --help
  ```

---

## Installed Software Inventory

### Language Runtimes & Tools (`shared/mise.toml` via `mise`)
- **Node.js** (`node = "latest"`, includes `npm` and `npx`)
- **Java OpenJDK** (`java = "latest"`, Eclipse Temurin; automatically manages `JAVA_HOME`)
- **Python 3** (`python = "latest"`, includes `pip`)
- **Rust & Cargo** (`rust = "latest"`, managed via `rustup`; includes `rustc`, `cargo`, `rustfmt`, and `clippy`)
- **Android CLI** (`android-cli = "latest"`, official `android` CLI for creating projects, building/running apps, and managing SDKs & emulators)

### Shared CLI Tools (`shared/Brewfile` via Homebrew)
- **mise** (`mise`) — Polyglot runtime version, environment variable, and task manager
- **CMake** (`cmake`) — Cross-platform build system generator
- **Kubernetes CLI** (`kubectl`), **Minikube** (`minikube`), **Helm** (`helm`), **K9s** (`k9s`)
- **Ripgrep** (`ripgrep`), **fd** (`fd`), **bat** (`bat`)
- **Git** (`git`) & **Git LFS** (`git-lfs`) — Installed via `macos/Brewfile` on macOS and host distro packages (`linux/packages.conf`) on Linux

### GUI Applications & Platform Services

| Application | macOS (`macos/Brewfile`) | Linux (`linux/packages.conf`) | Category |
| :--- | :--- | :--- | :--- |
| **Docker** | `docker-desktop` (Cask) + `docker` / `docker-compose` | Official Docker repo / installer (`docker-ce` + Compose plugin) | Containers & DevOps |
| **Freelens** | `freelens` (Cask) | `app.freelens.Freelens` (Flathub) | Kubernetes IDE |
| **Beekeeper Studio** | `beekeeper-studio` (Cask) | `io.beekeeperstudio.Studio` (Flathub) | Database Manager |
| **Insomnia** | `insomnia` (Cask) | `rest.insomnia.Insomnia` (Flathub) | API Client |
| **Zed** | `zed` (Cask) | Official installer (`zed.dev/install.sh`) | AI & Code Editors |
| **Visual Studio Code** | `visual-studio-code` (Cask) | `com.visualstudio.code` (Flathub) | AI & Code Editors |
| **GitHub Desktop** | `github` (Cask) | `io.github.shiftey.Desktop` (Flathub) | AI & Code Editors |
| **Ollama** | `ollama-app` (Cask) | Official installer (`ollama.com/install.sh`) | Local LLM Runner |
| **Antigravity** | `antigravity` (Cask) | Official AppImage (`~/Applications/Antigravity.AppImage`) | Agent Orchestration |
| **T3 Code** | `t3-code` (Cask) | Official AppImage (`~/Applications/T3-Code.AppImage`) | Agent Orchestration |
| **Raspberry Pi Imager** | `raspberry-pi-imager` (Cask) | `org.raspberrypi.rpi-imager` (Flathub) | Embedded & Hardware |
| **Waterfox** | `waterfox` (Cask) | `net.waterfox.waterfox` (Flathub) | Web Browser |
| **Ungoogled Chromium** | `ungoogled-chromium` (Cask) | `io.github.ungoogled_software.ungoogled_chromium` (Flathub) | Web Browser |
| **FreeCAD** | `freecad` (Cask) | `org.freecad.FreeCAD` (Flathub) | 3D & CAD |
| **SolidCraft** | `solidcraft` (Cask) | Official AppImage (`~/Applications/SolidCraft.AppImage`) | 3D & CAD |
| **Autodesk Fusion** | `autodesk-fusion` (Cask) | Skipped (macOS-only) | 3D & CAD |
| **OrcaSlicer** | `orcaslicer` (Cask) | `com.orcaslicer.OrcaSlicer` (Flathub) | 3D & CAD |
| **Blender** | `blender` (Cask) | `org.blender.Blender` (Flathub) | 3D & CAD |
| **GIMP** | `gimp` (Cask) | `org.gimp.GIMP` (Flathub) | Graphics & Vector Design |
| **Inkscape** | `inkscape` (Cask) | `org.inkscape.Inkscape` (Flathub) | Graphics & Vector Design |
| **LibreOffice** | `libreoffice` (Cask) | `org.libreoffice.LibreOffice` (Flathub) | Office Suite |
| **mGBA** | `mgba-app` (Cask) | `io.mgba.mGBA` (Flathub) | Gaming & Emulation |
| **melonDS** | Official Release (`melonDS.app`) | `net.kuribo64.melonDS` (Flathub) | Gaming & Emulation |
| **PCSX2** | `pcsx2` (Cask) | `net.pcsx2.PCSX2` (Flathub) | Gaming & Emulation |
| **PPSSPP** | `ppsspp-emulator` (Cask) | `org.ppsspp.PPSSPP` (Flathub) | Gaming & Emulation |
| **Vita3K** | Official Release (`Vita3K.app`) | `org.vita3k.Vita3K` (Flathub) | Gaming & Emulation |
| **COSMIC Show Desktop** | N/A (Pop!_OS only) | `cosmic-ext-showdesktop` (built from source on Pop!_OS) | Desktop Utilities |
| **Maccy, Scroll Reverser, Caffeine** | Casks | Skipped (macOS-only) | macOS Utilities |

---

## License

Licensed under the [MIT License](LICENSE).
