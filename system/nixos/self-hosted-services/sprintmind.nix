{
  config,
  inputs,
  lib,
  ...
}:
# Runs Sprintmind (github.com/s1n7ax/sprintmind, docs/homelab.md) in a VM of
# its own. The VM joins the tailnet as `sprintmind`, updates itself from the
# repo's main branch, and keeps everything on /var/lib/sprintmind-vm/disk.qcow2,
# which nothing backs up.
#
# The tailnet policy has to limit `tag:sprintmind` before the VM joins: with the
# default allow-all policy its agents reach every tailnet device.
#
# Console without any network: `sudo sprintmind-vm-console`.
# Journal: `journalctl -u sprintmind-vm`.
let
  username = config.settings.username;
  tailscaleSecret = "sprintmind/tailscale";
in
with lib;
{
  imports = [ inputs.sprintmind.nixosModules.homelab ];

  config = mkIf config.features.homelab.sprintmind.enable {
    sops.secrets.${tailscaleSecret} = { };

    services.sprintmind-vm = {
      enable = true;
      sshKeys = config.users.users.${username}.openssh.authorizedKeys.keys ++ [
        # The homelab's own key, for `ssh root@sprintmind` from here.
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIC9oqOZWlWsqeHuQqqWksXNmkEl1q71UBPeF5WlOI/qj s1n7ax@homelab"
      ];
      tailscaleAuthKeyFile = config.sops.secrets.${tailscaleSecret}.path;
      # Shares the system drive with the other services; it can grow later but
      # never shrink.
      diskGiB = 40;
    };
  };
}
