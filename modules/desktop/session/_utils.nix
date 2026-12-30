# Wayland session stack (niri, sway) — utilities used by their configs: clipboard
# (wl-clipboard + cliphist history), media/brightness keys, wallpaper, wifi, audio mixer.
# Screenshots: Print is screenshot-annotate and Alt+Print is screenshot-annotate
# window (both below); niri's built-in UI is on Shift+Print / Ctrl+Print.
{ pkgs, ... }:

{
  environment.systemPackages = with pkgs; [
    # screenshot-annotate — freeze the focused output and open it in satty,
    # fullscreen with the crop tool (re-croppable, unlike slurp). Enter copies,
    # saves where niri saves them, and exits; Escape discards. With `window`,
    # the focused window instead (no crop tool), in the same satty.
    (writeShellApplication {
      name = "screenshot-annotate";
      runtimeInputs = [
        grim
        satty
        wl-clipboard
        jq
        coreutils
      ];
      text = ''
        mkdir -p "$HOME/Pictures/Screenshots"
        out="$HOME/Pictures/Screenshots/Screenshot from %Y-%m-%d %H-%M-%S.png"
        satty_common=(
          --copy-command wl-copy
          --output-filename "$out"
          --actions-on-enter "save-to-clipboard,save-to-file,exit"
          --actions-on-escape exit
        )

        case ''${1:-screen} in
          screen)
            if [[ -n ''${SWAYSOCK:-} ]]; then
              output=$(swaymsg -t get_outputs | jq -r '.[] | select(.focused) | .name')
            else
              output=$(niri msg --json focused-output | jq -r .name)
            fi
            grim -o "$output" -t ppm - | satty -f - \
              --fullscreen current-screen \
              --initial-tool crop \
              "''${satty_common[@]}"
            ;;
          window)
            if [[ -n ''${SWAYSOCK:-} ]]; then
              # The window's contents, without its border or title bar.
              geometry=$(swaymsg -t get_tree | jq -r '
                first(.. | objects | select(.focused == true and .type != "workspace")
                  | "\(.rect.x + .window_rect.x),\(.rect.y + .window_rect.y) \(.window_rect.width)x\(.window_rect.height)")')
              [[ -n $geometry ]] || exit 0
              grim -g "$geometry" -t ppm - | satty -f - "''${satty_common[@]}"
            else
              # niri can't report a window's position, and its own window
              # screenshot always goes to the clipboard. Wait until it says the
              # picture is there (an older image may be), then hand it to satty
              # and empty the clipboard: only Enter in satty copies.
              exec {events}< <(exec niri msg --json event-stream)
              read -r -t 5 -u "$events" _ # connected
              niri msg action screenshot-window --write-to-disk false
              event=
              until [[ $event == '{"ScreenshotCaptured"'* ]]; do
                read -r -t 5 -u "$events" event || exit 0 # no focused window
              done
              exec {events}<&-
              { wl-paste -t image/png; wl-copy --clear; } | satty -f - "''${satty_common[@]}"
            fi
            ;;
          *)
            echo "usage: screenshot-annotate [screen|window]" >&2
            exit 1
            ;;
        esac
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
