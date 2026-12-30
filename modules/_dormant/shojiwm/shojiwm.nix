# DORMANT — reference only, nothing loads this file (import-tree skips `_`).
# To bring it back: move it to modules/desktop/, import
# flake.modules.nixos.shojiwm-trial in modules/hosts/spectre.nix, and add the input:
#   shojiwm.url = "github:bea4dev/ShojiWM"; # trial pin: 8ef3fad4fffd
#   shojiwm.inputs.nixpkgs.follows = "nixpkgs";
# ~/.config/shojiwm is still there.
#
# ShojiWM trial (spectre only): a boot-menu entry next to the default one that
# adds ShojiWM (github.com/bea4dev/ShojiWM, a Smithay compositor scripted in
# TypeScript) as a ly session. A specialisation, so the base system and the
# niri/sway sessions are untouched; its closure is built with every
# generation, though (there is no binary cache for it).
#
# Pinned by flake.lock: `nix flake update shojiwm` moves it. Upstream's shell
# (bea4dev/shoji-bar-4) needs a long local Rust build, so the bar is waybar
# (waybar.jsonc here), started from the user's ShojiWM config.
# That config (~/.config/shojiwm) is a copy of upstream's default, edited by hand;
# it binds Super+T (kitty), Super+Q (close) and, as edited, Super+Shift+E
# (shoji_wm --quit). Idle battery draw without a bar: no worse than sway.
{ inputs, ... }:

{
  flake.modules.nixos.shojiwm-trial =
    { username, ... }:
    {
      specialisation.shojiwm.configuration =
        { config, pkgs, ... }:
        {
          imports = [ inputs.shojiwm.nixosModules.default ];

          environment.etc."specialisation".text = "shojiwm";

          programs.shojiwm.enable = true;

          # For the ShojiWM config's Super+P region screenshot into satty.
          environment.systemPackages = with pkgs; [
            grim
            slurp
            satty
          ];

          # The bar: waybar (cached, light), not upstream's shell, which needs a
          # long local build. The ShojiWM config starts it with this file
          # (~/.config/shojiwm/src/index.tsx, a copy owned by the user).
          hjem.users.${username}.xdg.config.files."waybar/shojiwm.jsonc".source = ./waybar.jsonc;

          # Not programs.shojiwm.initConfig: that runs from the activation
          # script, which the systemd initrd runs before /home is mounted, so
          # the config landed in the root subvolume's /home and was hidden by
          # the @home mount (first trial boot: "failed to load
          # ~/.config/shojiwm/src/index.tsx"). A service ordered after the
          # mounts and before the greeter does the same, idempotently: it
          # keeps an existing config and re-links node_modules to the current
          # package.
          systemd.services.shojiwm-init-config = {
            description = "Initialize the ShojiWM config";
            wantedBy = [ "multi-user.target" ];
            after = [ "local-fs.target" ];
            before = [ "display-manager.service" ];
            serviceConfig = {
              Type = "oneshot";
              User = username;
              ExecStart = "${config.programs.shojiwm.package}/bin/shojiwm-init-config";
            };
          };
        };
    };
}
