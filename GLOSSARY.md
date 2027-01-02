# s1n7ax's NixOS configuration

The NixOS and nix-darwin configuration for one person's machines: the desktop, the homelab server, the orangepi and the MacBook.

## Language

**Desktop**:
The NixOS desktop PC running Hyprland, built from the `desktop` profile. Never the MacBook.
_Avoid_: PC, workstation

**Sprintmind board**:
The Sprintmind web app, served on the tailnet at `sprintmind.tail73fb28.ts.net`, where agent tickets are tracked.
_Avoid_: remote-agent board (its old name), the board site

**Sprintmind app**:
The Chrome app window on the desktop that opens the Sprintmind board; the only thing on the desktop that reaches the tailnet.
_Avoid_: remote-agent app (its old name), Sprintmind launcher, the Chrome app

**Stats dashboard**:
The Beszel web app on the homelab server that shows the server's load, disks and containers, with history.
_Avoid_: Homepage (a separate, disabled service), home dashboard (Home Assistant's Frequent card), monitoring

**Top bar**:
The status bar along the top of every monitor on the desktop.
_Avoid_: panel, status bar, Waybar

**Auto-suspend**:
The desktop suspending by itself after a stretch without keyboard or mouse input, unless a busy signal holds it off. It is not the screen turning off, which happens earlier and on its own timer.
_Avoid_: sleep, idle sleep

**Busy signal**:
One reason the desktop holds off auto-suspend, such as Stay awake, a running game, an agent session, a file copy or DigiKam's Import window. `power-profile can-sleep --explain` lists each one.
_Avoid_: reason to stay awake, wake lock, inhibitor
