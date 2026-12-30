# Host aspect: wsl — NixOS inside WSL, on the Windows side of manus. Terminal
# tools only: C, Claude Code, `uni`. No desktop, GPU drivers or games; those
# run on Windows. Install steps: README, "Installing on WSL".
{ flake, inputs, ... }:

{
  flake.modules.nixos.host-wsl =
    {
      pkgs,
      lib,
      username,
      ...
    }:
    {
      imports = [
        inputs.nixos-wsl.nixosModules.default
        flake.modules.nixos.base
        flake.modules.nixos.uni
      ];

      wsl = {
        enable = true;
        # Created by the module, uid 1000, passwordless sudo.
        defaultUser = username;
        # /etc/nixos in the install file: this repo, so `nixos-rebuild` works
        # before ~/nix-dots is cloned.
        tarball.configPath = ../..;
      };

      networking.hostName = "wsl"; # nh picks the host by this
      time.timeZone = "Europe/Bucharest"; # WSL doesn't pass Windows' on
      system.nixos.label = "NixOS-wsl";
      nix.channel.enable = false;

      environment.systemPackages = with pkgs; [
        # Claude Code. bubblewrap + socat are what its /sandbox needs.
        claude-code
        claude-agent-acp # Zed on Windows, opening a folder in WSL
        bubblewrap
        socat

        # C, as in dev.nix, plus valgrind and the system call man pages
        helix
        clang-tools
        simple-completion-language-server
        gcc
        gnumake
        gdb
        lldb
        valgrind
        man-pages
        man-pages-posix
        shellcheck

        git
        gh
        ripgrep
        fd
        jq
        tree
        eza # `ls`, see the alias below
        micro
        btop
        wget # VS Code's WSL server install
        uv
        python3
        zip
        unzip
      ];
      documentation.dev.enable = true;

      # NixOS' own ll and l aliases call ls, so they use eza too.
      environment.shellAliases.ls = "eza --group-directories-first";

      # Zed and VS Code download their own Linux helper into WSL; uv does the
      # same with Pythons.
      programs.nix-ld.enable = true;
      environment.localBinInPath = true;

      hjem.users.${username} = {
        user = username;
        directory = "/home/${username}";
        clobberFiles = true;
        xdg.config.files = {
          # The desktop's config, minus its wallpaper theme. WSL doesn't
          # announce true color, which the theme needs.
          "helix/config.toml".source = (pkgs.formats.toml { }).generate "helix-config.toml" (
            lib.recursiveUpdate (lib.importTOML ../../dotfiles/helix/config.toml) {
              theme = "tokyonight";
              editor.true-color = true;
            }
          );
          "helix/languages.toml".source = ../../dotfiles/helix/languages.toml;
          "helix/snippets/c.toml".source = ../../dotfiles/helix/snippets/c.toml;
        };
      };

      system.stateVersion = "26.11";
    };
}
