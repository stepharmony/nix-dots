# ShojiWM trial (spectre only): a boot-menu entry next to the default one that
# adds ShojiWM (github.com/bea4dev/ShojiWM, a Smithay compositor scripted in
# TypeScript) as a ly session. A specialisation, so the base system and the
# niri/sway sessions are untouched; its closure is built with every
# generation, though (there is no binary cache for it).
#
# Pinned by flake.lock: `nix flake update shojiwm` moves it. There is no bar
# yet — upstream's is a separate project (bea4dev/shoji-bar-4). The first thing
# to measure is idle battery draw (turbostat, as for the sway tuning).
{ inputs, ... }:

{
  flake.modules.nixos.shojiwm-trial =
    { username, ... }:
    {
      specialisation.shojiwm.configuration = {
        imports = [ inputs.shojiwm.nixosModules.default ];

        environment.etc."specialisation".text = "shojiwm";

        programs.shojiwm = {
          enable = true;
          # Copies the default config to ~/.config/shojiwm on activation.
          initConfig = {
            enable = true;
            users = [ username ];
          };
        };
      };
    };
}
