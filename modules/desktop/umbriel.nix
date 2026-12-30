# Umbriel trial: a boot-menu entry next to the default one that adds Umbriel
# (github.com/noctalia-dev/umbriel, wlroots, scrolling like niri) as a ly
# session. A specialisation, so the base system is untouched. niri is still
# there; the bar, launcher, notifications and lock screen are niri's.
# Config: dotfiles/umbriel/config.toml.
# A second entry, umbriel-noctalia, is the same with the Noctalia shell in
# place of those (dotfiles/umbriel/noctalia.toml, dotfiles/noctalia).
{
  flake.modules.nixos.umbriel-trial =
    { lib, username, ... }:
    let
      umbriel =
        { pkgs, ... }:
        {
          environment.etc."specialisation".text = "umbriel";

          programs.umbriel.enable = true;
          services.displayManager.defaultSession = "umbriel";

          environment.systemPackages = [
            # screenshot-annotate needs niri or sway: pick a region instead.
            (pkgs.writeShellApplication {
              name = "screenshot-region";
              runtimeInputs = with pkgs; [
                grim
                slurp
                satty
                wl-clipboard
              ];
              text = ''
                region=$(slurp) || exit 0
                mkdir -p "$HOME/Pictures/Screenshots"
                grim -g "$region" -t ppm - | satty -f - --copy-command wl-copy \
                  --output-filename "$HOME/Pictures/Screenshots/Screenshot from %Y-%m-%d %H-%M-%S.png" \
                  --actions-on-enter "save-to-clipboard,save-to-file,exit" --actions-on-escape exit
              '';
            })
          ];

          hjem.users.${username}.xdg.config.files = {
            "umbriel/config.toml".source = ../../dotfiles/umbriel/config.toml;
            "waybar/umbriel.jsonc".source = ../../dotfiles/waybar/umbriel.jsonc;
            "umbriel-mimeapps.list".source = ../../dotfiles/xdg/tiling-mimeapps.list;
          };
        };
    in
    {
      specialisation.umbriel.configuration = umbriel;

      specialisation.umbriel-noctalia.configuration = {
        imports = [ umbriel ];
        environment.etc."specialisation".text = lib.mkForce "umbriel-noctalia";

        programs.noctalia.enable = true;

        hjem.users.${username}.xdg.config.files = {
          "umbriel/base.toml".source = ../../dotfiles/umbriel/config.toml;
          "umbriel/config.toml".source = lib.mkForce ../../dotfiles/umbriel/noctalia.toml;
          "noctalia/config.toml".source = ../../dotfiles/noctalia/config.toml;
        };
      };
    };
}
