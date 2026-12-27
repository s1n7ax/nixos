{
  description = "My NixOS Configuration";

  outputs =
    {
      nixpkgs,
      nixpkgs-unstable,
      home-manager,
      sops-nix,
      quadlet-nix,
      microvm,
      nix-darwin,
      ...
    }@inputs:
    let
      system = "x86_64-linux";
      darwinPlatform = "aarch64-darwin";

      # TODO: Remove telaCircleFix overlay once upstream fixes dangling symlinks.
      # https://github.com/s1n7ax/nixos/issues/183
      #
      # Upstream tela-circle-icon-theme 2026-07-07 ships 3 dangling symlinks
      # (org.xfce.appfinder.svg -> edit-find.svg, xsi-addon-symbolic.svg ->
      # application-x-addon-symbolic.svg x2) which trips nixpkgs'
      # `noBrokenSymlinks` fixup check. Drop the danglers and skip the check
      # until upstream fixes it. See: vinceliuice/Tela-circle-icon-theme.
      telaCircleFix = final: prev: {
        tela-circle-icon-theme = prev.tela-circle-icon-theme.overrideAttrs (old: {
          dontCheckForBrokenSymlinks = true;
          postFixup = (old.postFixup or "") + ''
            find $out/share/icons -xtype l -delete || true
          '';
        });
      };

      # Home Manager wraps programs.neovim.package (neovim-unwrapped from
      # nixpkgs-unstable, 0.13+) with the stable pkgs.wrapNeovimUnstable, which
      # still expects share/applications/nvim.desktop. Neovim 0.13 renamed it to
      # org.neovim.nvim.desktop, so the stable wrapper fails. Use the unstable
      # wrapper so it matches the unwrapped package. Drop once stable nixpkgs
      # ships neovim 0.13.
      neovimWrapperFix = final: prev: {
        inherit (nixpkgs-unstable.legacyPackages.${prev.stdenv.hostPlatform.system}) wrapNeovimUnstable;
      };

      importPkgs =
        nixpkgsInput: targetSystem:
        import nixpkgsInput {
          system = targetSystem;
          config.allowUnfree = true;
          overlays = [
            telaCircleFix
          ]
          ++ nixpkgs.lib.optional (nixpkgsInput.outPath == nixpkgs.outPath) neovimWrapperFix;
        };

      pkgs = importPkgs nixpkgs system;

      pkgs-unstable = importPkgs nixpkgs-unstable system;

      args = {
        inherit inputs pkgs-unstable;
      };
      specialArgs = args;
      extraSpecialArgs = args;

      darwinArgs = {
        inherit inputs;
        pkgs-unstable = importPkgs nixpkgs-unstable darwinPlatform;
      };

      # Orange Pi 5 Plus (RK3588), booting through edk2-rk3588 UEFI on its SPI flash.
      orangepiPlatform = "aarch64-linux";
      orangepiArgs = {
        inherit inputs;
        pkgs-unstable = importPkgs nixpkgs-unstable orangepiPlatform;
      };
    in
    {
      nixosConfigurations = {
        desktop = nixpkgs.lib.nixosSystem {
          inherit pkgs;
          inherit specialArgs;

          modules = [
            ./system/options.nix
            ./profile/desktop/configuration.nix
            quadlet-nix.nixosModules.quadlet
            microvm.nixosModules.host
            home-manager.nixosModules.home-manager
            {
              home-manager = {
                inherit extraSpecialArgs;
                useGlobalPkgs = true;
                useUserPackages = true;
                backupFileExtension = "hm-backup";
                users.s1n7ax = import ./profile/desktop/home.nix;
              };
            }
          ];
        };

        server = nixpkgs.lib.nixosSystem {
          inherit pkgs;
          inherit specialArgs;

          modules = [
            ./system/options.nix
            ./profile/server/configuration.nix
            quadlet-nix.nixosModules.quadlet
            microvm.nixosModules.host
            home-manager.nixosModules.home-manager
            {
              home-manager = {
                inherit extraSpecialArgs;
                useGlobalPkgs = true;
                useUserPackages = true;
                backupFileExtension = "hm-backup";
                users.s1n7ax = import ./profile/server/home.nix;
              };
            }
          ];
        };

        orangepi = nixpkgs.lib.nixosSystem {
          pkgs = importPkgs nixpkgs orangepiPlatform;
          specialArgs = orangepiArgs;

          modules = [
            ./system/options.nix
            ./profile/orangepi/configuration.nix
            quadlet-nix.nixosModules.quadlet
            microvm.nixosModules.host
            home-manager.nixosModules.home-manager
            {
              home-manager = {
                extraSpecialArgs = orangepiArgs;
                useGlobalPkgs = true;
                useUserPackages = true;
                backupFileExtension = "hm-backup";
                users.s1n7ax = import ./profile/orangepi/home.nix;
              };
            }
          ];
        };
      };

      darwinConfigurations = {
        macbook = nix-darwin.lib.darwinSystem {
          specialArgs = darwinArgs;

          modules = [
            ./profile/macbook/configuration.nix
          ];
        };
      };

      formatter.${system} = pkgs.nixfmt-tree;

      checks.${system} = {
        # The security_alerts, home_dashboard, air_zones and energy_meters Home Assistant
        # integrations: formatting, lint, unit tests and a syntax check of their frontend modules.
        security-alerts =
          pkgs.runCommand "security-alerts-check"
            {
              src = ./system/home-manager/self-hosted-services/home-assistant;
              nativeBuildInputs = [
                (pkgs.python3.withPackages (ps: [
                  ps.pytest
                  ps.pillow
                  ps.av
                ]))
                pkgs.ruff
                pkgs.nodejs
              ];
            }
            ''
              cp -r $src source
              chmod -R u+w source
              cd source
              ruff format --check --no-cache .
              ruff check --no-cache .
              python -m pytest
              for js in security_alerts/frontend/*.js home_dashboard/frontend/*.js; do
                node --check "$js"
              done
              touch $out
            '';

        # The homelab's pre-rebuild Dropbox backup, run against fake service data.
        homelab-backup = pkgs.callPackage ./system/nixos/self-hosted-services/homelab-backup/check.nix { };

        # The setup script that gives Claude Code cloud sessions the skills
        # and agents, run against a throwaway HOME.
        claude-cloud-setup = pkgs.callPackage ./system/home-manager/applications/dev/ai/cloud/check.nix { };

        # The tmux workspace session, run against a real tmux server and a fake ssh.
        tmux-workspace = pkgs.callPackage ./system/home-manager/applications/tmux/check.nix { };

        # The desktop's busy check (DigiKam's Import window, disk throughput)
        # and power-watch's disk sampling, run against fake data.
        power-profile = pkgs.callPackage ./system/nixos/hardware/power-profile/check.nix { };

        # The remote-agent app's tailnet control and launcher, run against a
        # fake tailscale and Chrome.
        remote-agent = pkgs.callPackage ./system/home-manager/applications/remote-agent/check.nix { };

        # The top bar's Bluetooth and Wi-Fi menus; building them shellchecks them.
        top-bar-menus =
          let
            menus = pkgs.callPackage ./system/home-manager/applications/top-bar/package.nix { };
          in
          pkgs.linkFarmFromDrvs "top-bar-menus" [
            menus.bluetooth-menu
            menus.wifi-menu
          ];
      };
    };

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    hardware.url = "github:nixos/nixos-hardware";
    neovim-nightly-overlay.url = "github:nix-community/neovim-nightly-overlay";
    quadlet-nix.url = "github:SEIAROTg/quadlet-nix";
    microvm = {
      url = "github:microvm-nix/microvm.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/nix-darwin-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager-master = {
      url = "github:nix-community/home-manager/master";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    # qmd (github.com/tobi/qmd) isn't in nixpkgs; pi-memory's memory_search
    # needs it on PATH. No nixpkgs follows: its bun node_modules FOD hash is
    # pinned against its own lock.
    qmd.url = "github:tobi/qmd";
    # Anthropic's official Claude Code plugins. Claude Code installs them
    # itself; the other agents only get the frontend-design skill from here.
    # See system/home-manager/applications/dev/ai/skills/default.nix.
    claude-plugins-official = {
      url = "github:anthropics/claude-plugins-official";
      flake = false;
    };
    # Sinhala Singlish keymap (si-ouc) for fcitx5-m17n; see
    # system/home-manager/applications/sinhala.nix.
    open-unicode-converter-m17n = {
      url = "github:s1n7ax/open-unicode-converter-m17n";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    secrets = {
      url = "git+ssh://git@github.com/s1n7ax/nix-secrets.git?ref=main&shallow=1";
      flake = false;
    };
  };
}
