# ShojiWM trial (spectre only): a boot-menu entry next to the default one that
# adds ShojiWM (github.com/bea4dev/ShojiWM, a Smithay compositor scripted in
# TypeScript) as a ly session. A specialisation, so the base system and the
# niri/sway sessions are untouched; its closure is built with every
# generation, though (there is no binary cache for it).
#
# Pinned by flake.lock: `nix flake update shojiwm` moves it. There is no bar
# yet — upstream's is a separate project (bea4dev/shoji-bar-4), which its
# default config (~/.config/shojiwm) expects for the launcher, panels and
# wallpaper. The default config binds Super+T (kitty) and Super+Q (close) but
# nothing that quits the session. The first thing to measure is idle battery
# draw (turbostat, as for the sway tuning).
{ inputs, ... }:

{
  flake.modules.nixos.shojiwm-trial =
    { username, ... }:
    {
      specialisation.shojiwm.configuration =
        { config, ... }:
        {
          imports = [ inputs.shojiwm.nixosModules.default ];

          environment.etc."specialisation".text = "shojiwm";

          programs.shojiwm.enable = true;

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
