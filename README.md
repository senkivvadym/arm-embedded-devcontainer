# ARM Embedded Dev Container

Shared container image for bare-metal ARM firmware development (STM32, etc.) and CI builds using CMake, Ninja, LLVM tooling, and the ARM GNU Toolchain.

## Included Toolchain

- **Base OS:** Ubuntu 26.04 (`ubuntu:26.04`)
- **ARM Compiler:** ARM GNU Toolchain `15.3.rel2` (`arm-none-eabi-gcc` `15.3.1`) in `/opt/arm-toolchain`
- **Host Compiler & Build System:** `build-essential` (`gcc`/`g++`), CMake `4.4.4`, Ninja, `ccache`, Python 3
- **LLVM / Clang Tooling (`22`):** `clangd`, `clang-tidy`, `clang-format`
- **Static Analysis & Documentation:** `cppcheck` `2.23.0` (built with PCRE2 rules & matchcompiler), `doxygen` `1.18.0` in `/opt/doxygen`
- **Debugging & Flashing:** OpenOCD `0.12.0`, `gdb-multiarch`, `stlink-tools`, `usbutils`
- **Utilities:** `git`, `openssh-client`, `curl`, `zip`, `unzip`, `xz-utils`, `less`, `procps`

### Image Design Notes

- **Non-root user (`dev`):** Ubuntu's default UID/GID `1000` user is renamed to `dev` (`/home/dev`, `/bin/bash`). `sudo` is intentionally not installed.
- **CI compatibility:** The image keeps `USER root` by default for GitHub Actions `container:` jobs. Dev Containers drop privileges via `"remoteUser": "dev"`, and local Docker runs should pass `--user dev`.
- **Named volume ownership helper:** `/usr/local/bin/entrypoint.sh` (registered via `devcontainer.metadata`) fixes ownership of freshly created root-owned Docker named volumes when `FIX_UID_DIRS` is set (colon-separated paths, e.g. `/home/dev/.cache/ccache`), defaulting to `FIX_UID=dev:dev`. It is a no-op when `FIX_UID_DIRS` is unset.

## Image Tags

Images are published to GitHub Container Registry (`ghcr.io/senkivvadym/arm-embedded-devcontainer`):

| Tag | Description |
| --- | --- |
| `:v2.2.0` | Exact release tag (recommended for reproducible builds) |
| `:v2.2` | Latest patch release in the `v2.2.x` series |
| `:latest` | Latest build from `main` (avoid in pinned project configs) |

## Quick Start (Dev Container)

In consumer repositories, point `.devcontainer/devcontainer.json` to a pinned release tag and run as the non-root `dev` user:

```jsonc
{
  "name": "arm-firmware-dev",
  "image": "ghcr.io/senkivvadym/arm-embedded-devcontainer:v2.2.0",
  "remoteUser": "dev"
}
```

## Recommended Dev Container Example

This configuration follows Dev Container best practices: pinned image version, non-root `remoteUser`, persistent `ccache` volume with automatic ownership handling, and a strictly scoped `clangd` query driver.

```jsonc
{
  "name": "arm-firmware-dev",
  "image": "ghcr.io/senkivvadym/arm-embedded-devcontainer:v2.2.0",
  "remoteUser": "dev",
  "mounts": [
    "source=${localWorkspaceFolderBasename}-ccache,target=/home/dev/.cache/ccache,type=volume"
  ],
  "containerEnv": {
    "FIX_UID_DIRS": "/home/dev/.cache/ccache"
  },
  "customizations": {
    "vscode": {
      "settings": {
        "cortex-debug.armToolchainPath": "/opt/arm-toolchain/bin",
        "cortex-debug.openocdPath": "/usr/bin/openocd",
        "cmake.sourceDirectory": "${workspaceFolder}",
        "cmake.configurePreset": "arm-gcc-debug",
        "clangd.arguments": [
          "--query-driver=/opt/arm-toolchain/bin/arm-none-eabi-*",
          "--header-insertion=never",
          "--background-index"
        ],
        "editor.formatOnSave": true,
        "[c]": {
          "editor.defaultFormatter": "llvm-vs-code-extensions.vscode-clangd"
        },
        "[cpp]": {
          "editor.defaultFormatter": "llvm-vs-code-extensions.vscode-clangd"
        }
      },
      "extensions": [
        "ms-vscode.cmake-tools",
        "llvm-vs-code-extensions.vscode-clangd",
        "marus25.cortex-debug",
        "jeff-hykin.better-cpp-syntax"
      ]
    }
  }
}
```

> **Note:** Point `clangd` at your CMake build directory via `"--compile-commands-dir=${workspaceFolder}/build"` (or configure a `.clangd` file) if your preset outputs `compile_commands.json` outside the workspace root.

## Optional: USB Debug Probe Passthrough (Linux)

Avoid `--privileged`, `--group-add root`, or mounting all of `/dev/bus/usb` when a narrower device mapping works. Instead:

1. Configure host `udev` rules for your probe (e.g., ST-LINK / J-Link / CMSIS-DAP) granting access to a dedicated host group such as `plugdev`.
2. Pass only the probe's device node (or its host group GID) in `devcontainer.json`:

```jsonc
{
  "runArgs": [
    "--device=/dev/stlinkv2-1"
  ]
}
```

If your probe enumerates dynamically under `/dev/bus/usb`, scope access with `--device-cgroup-rule="c 189:* rmw"`, a bind mount `"source=/dev/bus/usb,target=/dev/bus/usb,type=bind"`, and `--group-add=<host-plugdev-gid>` matching your host `udev` rule rather than `root`.

> **Windows / macOS:** Docker Desktop does not expose host USB devices directly into Linux containers. Run OpenOCD on the host and connect `cortex-debug` over TCP (`gdbTarget: "host.docker.internal:3333"`), or attach probes via `usbipd-win` on WSL 2.

## CI and Local CLI Usage

### GitHub Actions

```yaml
jobs:
  build:
    runs-on: ubuntu-latest
    container:
      image: ghcr.io/senkivvadym/arm-embedded-devcontainer:v2.2.0
    steps:
      - uses: actions/checkout@v4
      - run: cmake --preset arm-gcc-release && cmake --build --preset arm-gcc-release
```

### Local Docker CLI

```bash
docker run --rm -it \
  --user dev \
  -v "$PWD:/workspace" \
  -w /workspace \
  ghcr.io/senkivvadym/arm-embedded-devcontainer:v2.2.0
```
