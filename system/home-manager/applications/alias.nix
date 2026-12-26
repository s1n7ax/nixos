{
  lib,
  config,
  pkgs,
  ...
}:
let
  nixosConfigPath = if pkgs.stdenv.isDarwin then "~/nixos" else "~/Workspace/nixos";

  linuxNixAliases = {
    nixos = "cd ~/Workspace/nixos && sudo nix flake update && sudo nixos-rebuild switch --upgrade --flake ./#desktop";
    nixos-clean = "nix-collect-garbage -d && sudo nix-collect-garbage -d && sudo /run/current-system/bin/switch-to-configuration boot && sudo nix-store --optimise";
  };

  darwinNixAliases = {
    mac-update = "cd ~/nixos && nix flake update";
    mac-rebuild = "sudo /run/current-system/sw/bin/darwin-rebuild switch --flake ~/nixos#macbook";
    mac-clean = "nix-collect-garbage -d && sudo nix-collect-garbage -d && nix-store --optimise";
  };

  alias = {
    # ssh
    dev = "kitten ssh dev";
    agent = "cursor-agent --yolo";

    # kubectl
    k = "kubectl";
    kgg = "kubectl get all";
    kg = "kubectl get";
    kd = "kubectl delete";
    kc = "kubectl create";
    ka = "kubectl apply";

    # docker compose
    dd = "docker compose";
    ddu = "docker compose up -d";
    ddd = "docker compose down";
    ddr = "docker compose restart";
    dde = "docker compose exec";
    ddb = "docker compose build";

    t = "tmux new-session -A -s main";
    n = "nvim";
    nv = "neovide";
    f = "yazi";
    lg = "lazygit";
    ld = "lazydocker";
    yt = "yt-dlp";

    # backup: upload albums to cloud, remove local only after verified intact
    # (checksum catches partial/broken files; safe on fuse mounts like Dropbox)
    # digiKam's databases (and their SQLite -wal/-shm/-journal files), its
    # trash and .claude stay local
    backup-upload = ''rsync -av --checksum --remove-source-files --exclude="/digikam4.db*" --exclude="/recognition.db*" --exclude="/similarity.db*" --exclude="/thumbnails-digikam.db*" --exclude=".dtrash/" --exclude=".claude/" ~/Pictures/albums/ ~/"Drives/Dropbox/Camera Album/"'';
    h = "start-hyprland";
    rm = "trash";
    p = "pnpm";
    px = "pnpm dlx";

    # rust alternatives
    cat = "bat";
    ls = "eza -lg";
    l = "eza -lg";
    ll = "eza -lg";
    find = "fd";
    grep = "rg";

    # git
    g = "git";
    gcl = "git clean -dxf -e '.env' -e '.env.local'";
    gf = "git fetch -a";
    ga = "git add";
    gl = "git log --oneline";
    gla = "git log";
    gst = "git status";
    gs = "git switch";
    gp = "git pull";
    gP = "git push";
    gc = "git commit -m";
    gch = "git checkout";
    gb = "git branch";
    gd = "git diff";

    # devcontainer
    dc = "devcontainer --workspace-folder .";
    dcu = ''
      devcontainer up \
        --workspace-folder . \
        --mount 'type=bind,source=/home/s1n7ax/.config/nvim,target=/root/.config/nvim'
    '';

    dcr = ''
      devcontainer up \
        --workspace-folder . \
        --mount 'type=bind,source=/home/s1n7ax/.config/nvim,target=/root/.config/nvim' \
        --remove-existing-container
    '';
    dcn = "devcontainer exec --workspace-folder . nvim";
    dcs = "devcontainer exec --workspace-folder . bash";

    # edit
    nh = "run-command-at 'nvim' ~/.config/home-manager; ";
    nn = "run-command-at 'nvim' ~/.config/nvim;";
    nx = "run-command-at 'nvim' ${nixosConfigPath};";
    no = "run-command-at 'nvim' ~/Notes;";
    np = "run-command-at 'nvim' $(project-menu)";

    # lazygit
    lh = "run-command-at 'lazygit' ~/.config/home-manager";
    ln = "run-command-at 'lazygit' ~/.config/nvim";
    la = "run-command-at 'lazygit' ~/.config/astronvim";
    lo = "run-command-at 'lazygit' ~/Notes";
    lp = "run-command-at 'lazygit' (project-menu)";

    # locations
    cd = "z";
    cdw = "cd ~/Workspace";
    cdn = "cd /etc/nixos";

    # home manager
    hm = "cd ~/Workspace/home-manager && nix flake update && home-manager --impure switch --refresh --flake ./#desktop";
  }
  // lib.optionalAttrs pkgs.stdenv.isLinux linuxNixAliases
  // lib.optionalAttrs pkgs.stdenv.isDarwin darwinNixAliases;
in
lib.mkIf config.features.cli.alias.enable {
  home.shellAliases = alias;
  programs.fish.shellAliases = alias;
}
