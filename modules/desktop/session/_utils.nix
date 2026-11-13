# Wayland session stack (niri, sway) — utilities used by their configs: clipboard
# (wl-clipboard + cliphist history), media/brightness keys, wallpaper, wifi, audio mixer.
# Screenshots: Print is screenshot-annotate (below); niri's built-in UI is on
# Shift+Print / Ctrl+Print / Alt+Print.
{ pkgs, ... }:

{
  environment.systemPackages = with pkgs; [
    # screenshot-annotate — freeze the focused output and open it in satty,
    # fullscreen with the crop tool (re-croppable, unlike slurp). Enter copies,
    # saves where niri saves them, and exits; Escape discards.
    (writeShellApplication {
      name = "screenshot-annotate";
      runtimeInputs = [
        grim
        satty
        wl-clipboard
        jq
      ];
      text = ''
        if [[ -n ''${SWAYSOCK:-} ]]; then
          output=$(swaymsg -t get_outputs | jq -r '.[] | select(.focused) | .name')
        else
          output=$(niri msg --json focused-output | jq -r .name)
        fi
        mkdir -p "$HOME/Pictures/Screenshots"
        grim -o "$output" -t ppm - | satty -f - \
          --fullscreen current-screen \
          --initial-tool crop \
          --copy-command wl-copy \
          --output-filename "$HOME/Pictures/Screenshots/Screenshot from %Y-%m-%d %H-%M-%S.png" \
          --actions-on-enter save-to-clipboard,save-to-file,exit \
          --actions-on-escape exit
      '';
    })
    wl-clipboard
    cliphist
    playerctl
    brightnessctl
    swaybg
    networkmanagerapplet # nm-applet (tray, spawned by config.kdl) + nm-connection-editor
    pavucontrol # audio mixer (right-click on waybar's volume)
  ];
}
