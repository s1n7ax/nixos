{
  lib,
  config,
  pkgs,
  pkgs-unstable,
  ...
}:
let
  # `o` on an image opens nsxiv with the folder's images, only where there is a
  # graphical session (not the MacBook, not the headless server).
  openImages = config.features.desktop.hyprland.enable;

  # nsxiv stops at the last image; this one wraps around to the first, and back.
  nsxivWrap = pkgs.nsxiv.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ./yazi-open-images/nsxiv-wrap-navigation.patch ];
  });
in
lib.mkIf config.features.cli.yazi.enable {
  programs.yazi = {
    enable = true;
    package = pkgs-unstable.yazi;
    enableFishIntegration = true;
    shellWrapperName = "y";
    plugins = lib.optionalAttrs openImages {
      open-images = pkgs.writeTextDir "main.lua" (
        builtins.replaceStrings [ "@nsxiv@" ] [ (lib.getExe nsxivWrap) ] (
          builtins.readFile ./yazi-open-images/main.lua
        )
      );
    };
    keymap = {
      mgr.prepend_keymap = [
        {
          on = "n";
          run = "arrow 1";
          desc = "Move cursor up";
        }
        {
          on = "e";
          run = "arrow -1";
          desc = "Move cursor down";
        }
        {
          on = "m";
          run = "leave";
          desc = "Go back";
        }
        {
          on = "i";
          run = "enter";
          desc = "Enter directory";
        }
        {
          on = "<Enter>";
          run = "enter";
          desc = "Enter directory";
        }
        {
          on = "<c-q>";
          run = "quit";
          desc = "Quit";
        }
        {
          on = "s";
          run = "search --via=rg";
          desc = "Search files by content via ripgrep";
        }
        {
          on = [
            "g"
            "s"
          ];
          for = "unix";
          run = "shell -- kc-share %s";
          desc = "Share selected files via KDEConnect";
        }
        {
          on = "!";
          for = "unix";
          run = ''shell "$SHELL" --block'';
          desc = "Open $SHELL here";
        }
        {
          on = [
            "'"
            "h"
          ];
          run = "cd ~";
          desc = "Go home";
        }
        {
          on = [
            "'"
            "a"
          ];
          run = "cd /run/media/s1n7ax";
          desc = "Go mounts";
        }
        {
          on = [
            "'"
            "c"
          ];
          run = "cd ~/.config";
          desc = "Go ~/.config";
        }
        {
          on = [
            "'"
            "l"
          ];
          run = "cd ~/.local";
          desc = "Go ~/.local";
        }
        {
          on = [
            "'"
            "d"
          ];
          run = "cd ~/.cache";
          desc = "Go ~/.cache";
        }
        {
          on = [
            "'"
            "d"
          ];
          run = "cd ~/Downloads";
          desc = "Go ~/Downloads";
        }
        {
          on = [
            "'"
            "<Space>"
          ];
          run = "cd --interactive";
          desc = "Jump interactively";
        }
        {
          on = [
            "g"
            "f"
          ];
          run = "follow";
          desc = "Follow hovered symlink";
        }
        {
          on = [
            "g"
            "r"
          ];
          for = "unix";
          run = "shell --block -- img-rotate %s";
          desc = "Rotate selected images 90 degrees clockwise";
        }
        {
          on = [
            "g"
            "c"
          ];
          for = "unix";
          run = "shell -- img-crop %s";
          desc = "Crop selected images to a four-point page selection";
        }
        {
          on = [
            "g"
            "p"
          ];
          for = "unix";
          run = "shell --block -- img-to-pdf %s && ya emit escape --select";
          desc = "Create output.pdf from selected images";
        }
        {
          on = [
            "g"
            "v"
          ];
          for = "linux";
          run = "shell --orphan -- losslesscut %h";
          desc = "Open hovered video in LosslessCut";
        }
      ]
      ++ lib.optionals openImages [
        {
          on = "o";
          for = "linux";
          run = "plugin open-images";
          desc = "Open hovered image with the folder's images, or open selected files";
        }
      ];
      pick.prepend_keymap = [
        {
          on = "n";
          run = "arrow 1";
          desc = "Move cursor up";
        }
        {
          on = "e";
          run = "arrow -1";
          desc = "Move cursor down";
        }
      ];
    };
  };
}
