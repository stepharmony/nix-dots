# Tiling-session launcher — rofi 2.x (native Wayland in niri, X11 in qtile):
# apps, clipboard picker, the wallpaper picker and the power menu. Config
# deployed by hjem to ~/.config/rofi/config.rasi.
{ pkgs, ... }:

let
  # power-menu — lock / log out / suspend / hibernate / reboot / shut down,
  # from the qtile bar's power button, and Mod+Shift+E there and in sway;
  # works in niri too.
  # Hibernate is only offered where logind allows it (not on manus).
  #
  # Before hibernating it checks the swapfile can take the image. When it
  # can't, the kernel freezes the screen for minutes while it frees memory,
  # then fails with "Image saving failed: -28" (ENOSPC). After that it quietly
  # thaws, and closing the lid gives a plain suspend. Seen on spectre after
  # 10 days of uptime with 19 of 32G swap used. The estimate: RAM in use
  # (MemTotal - MemAvailable) beyond /sys/power/image_size has to go to swap
  # first, then the image itself is written LZO-compressed, assumed at 70%
  # of its size, plus 1G of slack. If it doesn't fit, a notification says
  # how short it is instead.
  powerMenu = pkgs.writeShellApplication {
    name = "power-menu";
    runtimeInputs = with pkgs; [
      gawk
      libnotify
      rofi
      systemd
    ];
    text = ''
      hibernate() {
        local need free
        read -r need free < <(awk -v img="$(cat /sys/power/image_size)" '
          /^MemTotal:/ { total = $2 } /^MemAvailable:/ { avail = $2 }
          /^SwapFree:/ { free = $2 }
          END {
            img /= 1024; used = total - avail
            image = used < img ? used : img
            out = used > img ? used - img : 0
            printf "%d %d\n", out + image * 0.7 + 1048576, free
          }' /proc/meminfo)
        if ((need > free)); then
          notify-send -u critical -i dialog-warning "Not enough swap to hibernate" \
            "$(awk -v n="$need" -v f="$free" 'BEGIN {
              printf "Needs about %.1fG of swap, only %.1fG free.\nClose some apps (or reboot), then try again.", n / 1048576, f / 1048576 }')"
          return 1
        fi
        systemctl hibernate
      }


      options=("󰌾  Lock" "󰍃  Log out" "󰒲  Suspend")
      if [[ $(busctl call org.freedesktop.login1 /org/freedesktop/login1 \
        org.freedesktop.login1.Manager CanHibernate 2>/dev/null) == 's "yes"' ]]; then
        options+=("󰋊  Hibernate")
      fi
      options+=("󰜉  Reboot" "󰐥  Shut down")

      choice=$(printf '%s\n' "''${options[@]}" | rofi -dmenu -i -p power -no-custom) || exit 0
      case ''${choice#*  } in
        Lock) loginctl lock-session ;;
        "Log out")
          if [[ -n ''${NIRI_SOCKET:-} ]]; then
            niri msg action quit --skip-confirmation
          elif [[ -n ''${SWAYSOCK:-} ]]; then
            swaymsg exit
          elif [[ -n ''${UMBRIEL_SOCKET:-} ]]; then
            umbriel msg session-quit skip-confirmation
          elif [[ ''${XDG_CURRENT_DESKTOP:-} == qtile ]]; then
            qtile cmd-obj -o cmd -f shutdown
          else
            loginctl terminate-session "''${XDG_SESSION_ID:-}"
          fi
          ;;
        Suspend) systemctl suspend ;;
        Hibernate) hibernate ;;
        Reboot) systemctl reboot ;;
        "Shut down") systemctl poweroff ;;
      esac
    '';
  };
in
{
  environment.systemPackages = [
    pkgs.rofi
    powerMenu
  ];
}
