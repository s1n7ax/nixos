# Welcome to my NixOS configuration

## Prerequisites

- You have to change the hardware-configuration.nix inside the profile to match
  your hardware

## How to use

- Clone the repository

```shell
git clone https://github.com/s1n7ax/nixos.git
```

- Update flakes

```shell
nix flake update
```

- Install the system

```shell
sudo nixos-rebuild switch --upgrade --flake ./#desktop
                                              #^^^^^^^^ profile name here
```

## Rebuilding Profiles

### Available Profiles

This configuration supports multiple profiles:
- **desktop**: Full desktop environment with gaming, multimedia, and development tools
- **server**: Minimal server profile with most desktop features disabled
- **macbook**: nix-darwin profile for Apple Silicon macOS (built with `darwin-rebuild`, not `nixos-rebuild`)

### Rebuild Commands

#### Desktop Profile
```shell
# Build and switch to desktop profile
sudo nixos-rebuild switch --upgrade --flake ./#desktop

# Test desktop configuration without switching
sudo nixos-rebuild test --flake ./#desktop

# Build desktop configuration without switching
sudo nixos-rebuild build --flake ./#desktop
```

#### Server Profile
```shell
# Build and switch to server profile
sudo nixos-rebuild switch --upgrade --flake ./#server

# Test server configuration without switching
sudo nixos-rebuild test --flake ./#server

# Build server configuration without switching
sudo nixos-rebuild build --flake ./#server
```

#### macOS (macbook Profile)

This profile is managed by [nix-darwin](https://github.com/nix-darwin/nix-darwin),
so use `darwin-rebuild` instead of `nixos-rebuild`. The flake output is named
`macbook`, **not** the machine's hostname — always select it with `#macbook`.

First-time bootstrap (before `darwin-rebuild` exists on the system):

```shell
# Run darwin-rebuild straight from the nix-darwin flake to install it.
# --extra-experimental-features is required if nix-command/flakes aren't
# already enabled in the stock macOS Nix install.
sudo nix run --extra-experimental-features 'nix-command flakes' \
  nix-darwin/nix-darwin-26.05#darwin-rebuild -- switch --flake ~/nixos#macbook
```

After the first successful switch, `darwin-rebuild` is installed at
`/run/current-system/sw/bin`. Subsequent rebuilds:

`sudo` strips the Nix directories from `PATH` via `secure_path`, so a plain
`sudo darwin-rebuild` fails with `command not found`. Invoke it by full path:

```shell
# Build and switch to the macbook profile
sudo /run/current-system/sw/bin/darwin-rebuild switch --flake ~/nixos#macbook

# Build the macbook configuration without switching
sudo /run/current-system/sw/bin/darwin-rebuild build --flake ~/nixos#macbook

# Check what would change (dry run)
sudo /run/current-system/sw/bin/darwin-rebuild switch --flake ~/nixos#macbook --dry-run
```

> **Note:** the `--flake ~/nixos#macbook` argument is required. A bare
> `darwin-rebuild switch` defaults to the flake at `/etc/nix-darwin` keyed by
> hostname and will fail with a missing-`darwinConfigurations` attribute error.

##### Host toolchain

Dev tooling runs natively on macOS: the `macbook` profile imports the same
home-manager tree as the Linux profiles and enables the feature set in
`profile/macbook/host-options.nix` (neovim, fish, kitty, git/gh/acli, the
language toolchains, CLI utilities). There is no `linux-builder` VM — Docker is
provided by [colima](https://github.com/abiosoft/colima), started by
home-manager when `features.virtualization.docker` is on.

Secrets are not available on macOS: the `secrets` flake input and the sops
modules are imported only by `profile/common`, which the macbook profile does
not use.

Convenience aliases (see `system/home-manager/applications/alias.nix`, Darwin
half):

```shell
mac-update    # cd ~/nixos && nix flake update
mac-rebuild   # darwin-rebuild switch --flake ~/nixos#macbook
mac-clean     # garbage-collect and optimise the store
```

### Home Assistant: local text-to-speech

The server runs a Wyoming Piper container (`features.homelab.wyoming-piper`) on
`home-assistant-network`, with no port published on the host. Home Assistant's
config is not declarative here, so connect it once by hand:

1. Settings → Devices & services → Add integration → **Wyoming Protocol**.
2. Host `wyoming-piper`, port `10200`.

Automations can then speak with `tts.speak`, using the `piper` TTS entity as
the target.

### Homelab: stats dashboard

`features.homelab.beszel` runs [Beszel](https://beszel.dev): the server's CPU,
memory, disks and containers, with 30 days of history. It is open to anyone on
the LAN and the tailnet, and view-only.

- With Tailscale on: <https://homelab.tail73fb28.ts.net>. Install this one from
  the phone's browser to get a full-screen app.
- On the LAN: <http://192.168.1.110:8090>.

Before the first rebuild, add `beszel/token` to nix-secrets (any random text of
at most 64 characters, e.g. `openssl rand -hex 32`) and run
`nix flake update secrets`. The build fails without it.

### Dev VM: text-to-speech through the host

The dev VM has no sound card. `features.readAloud` is enabled in
`profile/dev-vm/options.nix` with `pulseServer = "tcp:10.0.2.2:4713"`: Piper
synthesizes inside the guest and `pacat` sends the PCM to the desktop's
PipeWire over the QEMU user-network host gateway. `system/nixos/utils/microvm.nix`
serves that port on the host's loopback only, so the guest plays through the
host's speakers and nothing on the LAN can reach it.

### Additional Commands

```shell
# Apply home-manager changes only (faster for user-level changes)
home-manager switch --flake ./#desktop

# Update flakes to latest versions
nix flake update

# Check flake syntax and evaluate
nix flake check

# Show what would be built/downloaded (dry run)
nixos-rebuild switch --flake ./#desktop --dry-run

# Garbage collect old generations
sudo nix-collect-garbage -d
```
