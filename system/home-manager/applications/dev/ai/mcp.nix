{
  config,
  lib,
  pkgs,
  ...
}:
let
  ai = config.features.development.ai;
  cfg = ai.mcp;

  /**
    ha-mcp only takes credentials from the environment. Read the token from
    sops at launch so it never lands in the store or a generated MCP config.

    It goes on PATH instead of the global server list: only this repo's
    .mcp.json starts it, so Home Assistant tools show up in this project and
    nowhere else. Pi's built-in MCP doesn't read .mcp.json, so Pi goes without.
  */
  homeAssistantMcp = pkgs.writeShellScriptBin "home-assistant-mcp" ''
    set -eu
    export HOMEASSISTANT_URL=${lib.escapeShellArg cfg.home-assistant.url}
    HOMEASSISTANT_TOKEN="$(< ${lib.escapeShellArg config.sops.secrets."home-assistant/mcp_token".path})"
    export HOMEASSISTANT_TOKEN
    exec ${lib.getExe pkgs.ha-mcp} "$@"
  '';

  /**
    Without this wrapper Chromium never starts. Claude Code's nixpkgs wrapper
    prefixes LD_LIBRARY_PATH with an alsa-lib built against a newer glibc than
    this Chromium, and every MCP server inherits it. Without `--isolated` the
    server puts its browser profile under PLAYWRIGHT_BROWSERS_PATH, which is
    the read-only store. `--output-dir` keeps its snapshots and logs out of
    the project the agent runs in.
  */
  playwrightMcp = pkgs.writeShellScript "playwright-mcp" ''
    unset LD_LIBRARY_PATH
    exec ${lib.getExe pkgs.playwright-mcp} --isolated \
      --output-dir "''${XDG_CACHE_HOME:-$HOME/.cache}/playwright-mcp" "$@"
  '';

  /**
    Slack's MCP has no dynamic client registration, so each client needs a
    pre-registered Slack app. The IDs below are the public ones Slack's docs
    give for Claude Code and Cursor (docs.slack.dev/ai/slack-mcp-server);
    Claude Code's app is registered for http://localhost:3118/callback and
    Cursor's for http://localhost:8787/callback; Pi reuses Cursor's app by
    sending that exact redirect URI.
  */
  slackUrl = "https://mcp.slack.com/mcp";
  slackClaudeClientId = "1601185624273.8899143856786";
  slackCursorClientId = "3660753192626.8903469228982";

  /**
    Per-client copy of the shared mcp.json, shaped the way programs.mcp shapes
    it, with client-specific attrs merged into individual servers.
  */
  mkMcpJson =
    name: overrides:
    (pkgs.formats.json { }).generate name {
      mcpServers = lib.mapAttrs (
        _: server:
        lib.hm.mcp.transformMcpServer {
          inherit server;
          extraTransforms = [ lib.hm.mcp.addType ];
          exclude = [ "serverUrl" ];
        }
      ) (lib.recursiveUpdate config.programs.mcp.servers overrides);
    };

  # Single MCP fleet, with each server enabled or disabled per-host through the
  # profile's features.development.ai.mcp.* options.
  servers =
    lib.optionalAttrs cfg.nixos.enable {
      nixos.command = lib.getExe pkgs.mcp-nixos;
    }
    // lib.optionalAttrs cfg.playwright.enable {
      playwright = {
        command = "${playwrightMcp}";
        args = lib.optional cfg.playwright.headless "--headless";
      };
    }
    // lib.optionalAttrs cfg.context7.enable {
      context7.command = lib.getExe pkgs.context7-mcp;
    }
    // lib.optionalAttrs cfg.svelte.enable {
      svelte = {
        command = "npx";
        args = [
          "-y"
          "@sveltejs/mcp"
        ];
      };
    }
    // lib.optionalAttrs cfg.nextjs.enable {
      nextjs = {
        command = "npx";
        args = [
          "-y"
          "next-devtools-mcp@latest"
        ];
      };
    }
    // lib.optionalAttrs cfg.tailwindcss.enable {
      tailwindcss = {
        command = "npx";
        args = [
          "-y"
          "tailwindcss-mcp-server"
        ];
      };
    }
    // lib.optionalAttrs cfg.chakra-ui.enable {
      chakra-ui = {
        command = "npx";
        args = [
          "-y"
          "@chakra-ui/react-mcp"
        ];
      };
    }
    // lib.optionalAttrs cfg.jira.enable {
      jira.url = "https://mcp.atlassian.com/v2/mcp";
    }
    // lib.optionalAttrs cfg.digitalocean.enable {
      digitalocean.url = "https://mcp.digitalocean.com/mcp";
    }
    // lib.optionalAttrs cfg.slack.enable {
      slack.url = slackUrl;
    };
in
{
  config = lib.mkIf ai.enable (
    lib.mkMerge [
      {
        programs.mcp = {
          enable = true;
          servers = servers;
        };
      }

      # Claude Code ignores ~/.config/mcp/mcp.json; home-manager wraps `claude`
      # with a generated --plugin-dir carrying the same server list instead. Pi
      # gets the shared instructions via ~/.pi/agent/AGENTS.md in pi.nix.
      (lib.mkIf ai.claude.enable {
        programs.claude-code.mcpServers = lib.recursiveUpdate servers (
          lib.optionalAttrs cfg.slack.enable {
            slack.oauth = {
              clientId = slackClaudeClientId;
              callbackPort = 3118;
            };
          }
        );
      })

      /**
        Pi's built-in MCP support reads only ~/.pi/agent/mcp.json, so link it
        to a copy of the shared file. The link is read-only: toggling a server
        globally in Pi's `/mcp` fails; "Disable in this project" writes
        .pi/mcp.json.

        Pi's default `codemode` exposure keeps a server's tools out of the
        model's tool list, so models that only check that list report the
        server as unavailable. Jira is exposed `direct` because that is also
        what the Atlassian server instructions assume, and Slack is exposed
        `direct` because writing to Slack or Jira is a routine step of the
        shared skills, not something worth a `searchTools` detour.
      */
      (lib.mkIf ai.pi.enable {
        home.file.".pi/agent/mcp.json".source = mkMcpJson "pi-mcp.json" (
          lib.optionalAttrs cfg.jira.enable {
            jira.exposure = "direct";
          }
          // lib.optionalAttrs cfg.slack.enable {
            slack.oauth = {
              clientId = slackCursorClientId;
              callbackUrl = "http://localhost:8787/callback";
            };
            slack.exposure = "direct";
          }
        );
      })

      /**
        The Cursor CLI reads ~/.cursor/mcp.json. Its static-OAuth key is
        `auth.CLIENT_ID`, which would switch Pi's OAuth off, so Cursor gets
        its own copy.
      */
      (lib.mkIf ai.cursor.enable {
        home.file.".cursor/mcp.json".source = mkMcpJson "cursor-mcp.json" (
          lib.optionalAttrs cfg.slack.enable {
            slack.auth.CLIENT_ID = slackCursorClientId;
          }
        );
      })

      /**
        home-manager's OpenCode transform drops unknown attrs and merges
        settings.mcp shallowly, so the whole Slack entry is restated here.
      */
      (lib.mkIf (ai.opencode.enable && cfg.slack.enable) {
        programs.opencode.settings.mcp.slack = {
          type = "remote";
          url = slackUrl;
          oauth.clientId = slackClaudeClientId;
        };
      })

      (lib.mkIf cfg.home-assistant.enable {
        sops.secrets."home-assistant/mcp_token" = { };
        home.packages = [ homeAssistantMcp ];
      })
    ]
  );
}
