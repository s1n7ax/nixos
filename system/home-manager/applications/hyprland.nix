{
  config,
  lib,
  inputs,
  pkgs,
  pkgs-unstable,
  ...
}:
let
  cursor_name = config.settings.cursor.name;
  cursor_size = config.settings.cursor.size;
  voice-indicator = pkgs.callPackage ./hyprland/voice-indicator { };
  powerProfile = config.features.hardware.power-profile;

  monitor = {
    output = "";
    mode = "3440x1440@144.00Hz";
    position = "auto";
    scale = 1.25;
  };

  # PowerDisplay(mode) for the power-profile CLI: eco/full refresh rate and
  # effects, loaded from the CLI's display file.
  powerDisplayLua =
    builtins.replaceStrings
      [ "@file@" "@output@" "@ecoMode@" "@fullMode@" ]
      [
        powerProfile.display.file
        monitor.output
        powerProfile.display.ecoMode
        powerProfile.display.fullMode
      ]
      (builtins.readFile ./hyprland/power-display.lua);
in
{
  disabledModules = [
    "services/window-managers/hyprland.nix"
    "services/hyprpaper.nix"
  ];

  imports = [
    "${inputs.home-manager-master}/modules/services/window-managers/hyprland.nix"
    "${inputs.home-manager-master}/modules/services/hyprpaper.nix"
  ];

  # Gated: the Hyprland module has no Darwin support, and enabling it
  # unconditionally breaks `nix eval` on hosts like macbook that import the
  # whole home-manager tree.
  config = lib.mkIf config.features.desktop.hyprland.enable {
    # Runs for the whole session and shows the dictation waveform whenever
    # hyprwhspr-rs reports it is recording or transcribing.
    systemd.user.services.voice-indicator = lib.mkIf config.features.desktop.hyprwhspr.enable {
      Unit = {
        Description = "On-screen indicator for hyprwhspr-rs dictation";
        PartOf = [ "graphical-session.target" ];
        After = [ "graphical-session.target" ];
      };
      Service = {
        ExecStart = "${voice-indicator}/bin/voice-indicator";
        Restart = "on-failure";
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };

    services.hyprpaper = {
      enable = true;
      # Must come from the same nixpkgs channel as the Hyprland compositor
      # (pkgs-unstable). A stable hyprpaper links a different libhyprwire /
      # libhyprtoolkit than the unstable compositor and crashes with
      # "Disconnected from pollfd id 0" (Backend.cpp:367).
      package = pkgs-unstable.hyprpaper;
      settings = {
        splash = false;
        preload = [ "~/.wallpaper/" ];
        wallpaper = [
          {
            monitor = "";
            path = "~/.wallpaper/";
            fit_mode = "cover";
          }
        ];
      };
    };

    wayland.windowManager.hyprland = {
      enable = true;
      package = config.settings.wm.package;
      configType = "lua";
      xwayland.enable = true;

      settings = {
        config = {
          xwayland = {
            force_zero_scaling = true;
          };

          input = {
            kb_layout = "us";
            repeat_delay = 190;
            repeat_rate = 200;
            follow_mouse = 1;
            touchpad = {
              natural_scroll = false;
            };
            sensitivity = -0.6;
            accel_profile = "flat";
            scroll_points = "1 1";
          };

          general = {
            gaps_in = 5;
            gaps_out = 10;
            border_size = 5;
            "col.active_border" = {
              colors = [
                "rgba(8a1671ff)"
                "rgba(8a132fff)"
              ];
              angle = 45;
            };
            "col.inactive_border" = "rgba(1c1b1c01)";
            layout = "master";
          };

          decoration = {
            shadow = {
              enabled = false;
              range = 4;
            };
            rounding = 10;
            blur = {
              enabled = false;
              size = 5;
              passes = 3;
              vibrancy = 0.5;
            };
          };

          master = {
            new_status = "slave";
          };
        }
        # A crashed lock screen (power-lock) restarts and takes the lock
        # over instead of leaving the "lockscreen died" screen.
        // lib.optionalAttrs (powerProfile.enable && powerProfile.idle.enable) {
          misc.allow_session_lock_restore = true;
        };

        env = [
          {
            _args = [
              "XCURSOR_THEME"
              cursor_name
            ];
          }
          {
            _args = [
              "XCURSOR_SIZE"
              cursor_size
            ];
          }
          {
            _args = [
              "HYPRCURSOR_THEME"
              cursor_name
            ];
          }
          {
            _args = [
              "HYPRCURSOR_SIZE"
              cursor_size
            ];
          }

          {
            _args = [
              "XDG_CURRENT_DESKTOP"
              "Hyprland"
            ];
          }
          {
            _args = [
              "XDG_SESSION_TYPE"
              "wayland"
            ];
          }
          {
            _args = [
              "XDG_SESSION_DESKTOP"
              "Hyprland"
            ];
          }
          {
            _args = [
              "QT_QPA_PLATFORM"
              "wayland;xcb"
            ];
          }
          {
            _args = [
              "QT_QPA_PLATFORMTHEME"
              "qt6ct"
            ];
          }
          {
            _args = [
              "QT_WAYLAND_DISABLE_WINDOWDECORATION"
              "1"
            ];
          }
          {
            _args = [
              "QT_AUTO_SCREEN_SCALE_FACTOR"
              "1"
            ];
          }
          {
            _args = [
              "MOZ_ENABLE_WAYLAND"
              "1"
            ];
          }
          {
            _args = [
              "GDK_SCALE"
              "1"
            ];
          }

          {
            _args = [
              "LIBVA_DRIVER_NAME"
              "nvidia"
            ];
          }
          {
            _args = [
              "__GLX_VENDOR_LIBRARY_NAME"
              "nvidia"
            ];
          }
          {
            _args = [
              "ELECTRON_OZONE_PLATFORM_HINT"
              "auto"
            ];
          }
        ];

        inherit monitor;

        animation = [
          {
            leaf = "workspaces";
            enabled = true;
            speed = 1;
            bezier = "default";
          }
          {
            leaf = "windows";
            enabled = false;
          }
          {
            leaf = "fade";
            enabled = false;
          }
        ];

        on = {
          _args = [
            "hyprland.start"
            (lib.generators.mkLuaInline ''
              function()
                hl.exec_cmd("${
                  # The remote-agent app replaces the login terminal where it
                  # exists; SUPER + Return still opens a terminal.
                  if config.features.desktop.remote-agent.enable then
                    "remote-agent open"
                  else
                    config.settings.terminal
                }")
                hl.exec_cmd("xdg-open 'https://'")
              end'')
          ];
        };

        bind = [
          {
            _args = [
              "SUPER + Return"
              (lib.generators.mkLuaInline ''hl.dsp.exec_cmd("${config.settings.terminal}")'')
            ];
          }
        ]
        # Toggle between English and Sinhala (the Sinhala side is whichever
        # scheme was used last). Hyprland consumes the key before fcitx5 sees
        # it, so fcitx5's own TriggerKeys cannot double-toggle.
        ++ lib.optionals config.features.desktop.sinhala.enable [
          {
            _args = [
              "SUPER + Space"
              (lib.generators.mkLuaInline ''hl.dsp.exec_cmd("fcitx5-remote -t")'')
            ];
          }
        ]
        # Power profile menu (E for energy): pick a profile or toggle
        # "Auto (follow games)".
        ++ lib.optionals powerProfile.enable [
          {
            _args = [
              "SUPER + ALT + E"
              (lib.generators.mkLuaInline ''hl.dsp.exec_cmd("power-profile menu")'')
            ];
          }
        ];
      };

      extraConfig =
        builtins.readFile ./hyprland/binds.lua
        + lib.optionalString powerProfile.enable ("\n" + powerDisplayLua);
    };

    home.file."Workspace/nixos/system/home-manager/applications/hyprland/.luarc.json".source =
      pkgs.writeText "hyprland-luarc.json"
        (
          builtins.toJSON {
            "$schema" = "https://raw.githubusercontent.com/LuaLS/vscode-lua/master/setting/schema.json";
            "workspace.library" = [
              "${config.settings.wm.package}/share/hypr/stubs"
            ];
          }
        );
  };
}
