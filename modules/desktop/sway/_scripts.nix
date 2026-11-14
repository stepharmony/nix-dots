# Sway session helpers, bound in dotfiles/sway/config: the niri behaviours
# sway has no command for.
{ pkgs, ... }:

let
  # sway-workspace down|up [move] — niri's focus-workspace-down/up and
  # move-column-to-workspace-down/up: the next or previous workspace on this
  # output, and going down from the last one opens a new empty workspace
  # (unless the current one is already empty). Calls closer than 150 ms
  # apart are dropped, niri's cooldown for the wheel binds.
  swayWorkspace = pkgs.writeShellApplication {
    name = "sway-workspace";
    runtimeInputs = with pkgs; [
      coreutils
      jq
    ];
    text = ''
      dir=''${1:-down}
      stamp=''${XDG_RUNTIME_DIR:-/tmp}/sway-workspace
      now=$(date +%s%3N)
      ((now - $(cat "$stamp" 2>/dev/null || echo 0) >= 150)) || exit 0
      echo "$now" >"$stamp"

      target=$(swaymsg -t get_workspaces | jq -r --arg dir "$dir" --arg move "''${2:-}" '
        (.[] | select(.focused)) as $cur
        | [.[] | select(.output == $cur.output and .num >= 0) | .num] as $here
        | [.[].num] as $all
        | if $dir == "up" then [$here[] | select(. < $cur.num)] | max // empty
          else ([$here[] | select(. > $cur.num)] | min)
            // (if $cur.representation == null and $move == "" then empty
                else first(range($cur.num + 1; $cur.num + 100) | select(. as $n | $all | index($n) | not)) end)
          end')
      [[ -n $target ]] || exit 0
      if [[ ''${2:-} == move ]]; then
        swaymsg -q "move container to workspace number $target, workspace number $target"
      else
        swaymsg -q "workspace number $target"
      fi
    '';
  };

  # sway-preset width|height [back] — niri's switch-preset-column-width /
  # -window-height: cycles the focused window through 1/3, 1/2 and 2/3 of
  # the workspace. Like every tiled resize in sway it needs a neighbour to
  # take the space from.
  swayPreset = pkgs.writeShellApplication {
    name = "sway-preset";
    runtimeInputs = [ pkgs.jq ];
    text = ''
      dim=''${1:-width}
      # Current size as a percentage of the workspace; gaps and borders put
      # it a little under the preset it was set to.
      pct=$(swaymsg -t get_tree | jq -r --arg d "$dim" '
        first(.. | objects | select(.type == "workspace") | . as $ws
          | .. | objects | select(.focused == true and .type == "con")
          | .rect[$d] * 100 / $ws.rect[$d] | round)')
      [[ -n $pct ]] || exit 0
      if [[ ''${2:-} == back ]]; then
        if ((pct - 3 > 50)); then next=50; elif ((pct - 3 > 33)); then next=33; else next=67; fi
      else
        if ((pct + 3 < 33)); then next=33; elif ((pct + 3 < 50)); then next=50; elif ((pct + 3 < 67)); then next=67; else next=33; fi
      fi
      swaymsg -q "resize set $dim $next ppt" || true
    '';
  };

  # screenshot-sway region|screen|window — niri's built-in screenshots
  # (Shift+Print / Ctrl+Print / Alt+Print): saved where niri saves them and
  # copied to the clipboard. Print itself is screenshot-annotate
  # (session/_utils.nix).
  screenshotSway = pkgs.writeShellApplication {
    name = "screenshot-sway";
    runtimeInputs = with pkgs; [
      coreutils
      grim
      slurp
      jq
      wl-clipboard
      libnotify
    ];
    text = ''
      dir=$HOME/Pictures/Screenshots
      mkdir -p "$dir"
      file=$dir/"Screenshot from $(date '+%Y-%m-%d %H-%M-%S').png"
      case ''${1:-region} in
        region)
          geometry=$(slurp) || exit 0
          grim -g "$geometry" "$file"
          ;;
        screen) grim -o "$(swaymsg -t get_outputs | jq -r '.[] | select(.focused) | .name')" "$file" ;;
        window)
          # The window's contents, without its border.
          geometry=$(swaymsg -t get_tree | jq -r '
            first(.. | objects | select(.focused == true and .type != "workspace")
              | "\(.rect.x + .window_rect.x),\(.rect.y + .window_rect.y) \(.window_rect.width)x\(.window_rect.height)")')
          [[ -n $geometry ]] || exit 0
          grim -g "$geometry" "$file"
          ;;
        *)
          echo "usage: screenshot-sway region|screen|window" >&2
          exit 1
          ;;
      esac
      wl-copy -t image/png <"$file"
      notify-send -t 2000 -i "$file" "Screenshot" "Saved and copied" || true
    '';
  };

  # sway-alttab daemon | step next|prev | commit — niri's Alt+Tab: hold Alt and
  # tap Tab to walk through windows, most recently used first; letting go of
  # Alt commits. Sway has no switcher, so the sway config's `alttab` mode does
  # the holding (Alt release exits it) and this keeps the order:
  #   daemon  watches focus events and keeps the most-recently-used list
  #           (autostart, dies with sway);
  #   step    the first step of a cycle freezes a snapshot of that list, so
  #           the focus changes of the cycle itself don't reshuffle it;
  #   commit  makes the chosen window the most recent and ends the cycle.
  swayAlttab = pkgs.writeShellApplication {
    name = "sway-alttab";
    runtimeInputs = with pkgs; [
      coreutils
      gnugrep
      jq
    ];
    text = ''
      dir=''${XDG_RUNTIME_DIR:-/tmp}
      mru=$dir/sway-alttab.mru
      snap=$dir/sway-alttab.snap
      cycle=$dir/sway-alttab.cycle

      # ids of every window, scratchpad excluded
      windows() {
        swaymsg -t get_tree | jq -r '
          [.nodes[] | select(.name != "__i3") | .. | objects
           | select((.type == "con" or .type == "floating_con") and .pid != null and (.nodes | length) == 0)
           | {id, focused}] | sort_by(.focused | not) | .[].id'
      }

      case ''${1:-} in
        daemon)
          windows >"$mru"
          swaymsg -t subscribe -m '["window"]' | jq --unbuffered -r '
            select(.change == "focus" or .change == "new" or .change == "close")
            | "\(.change) \(.container.id)"' | while read -r change id; do
            case $change in
              focus)
                [[ -e $cycle ]] && continue
                { echo "$id"; grep -vx "$id" "$mru" || true; } >"$mru.tmp"
                mv "$mru.tmp" "$mru"
                ;;
              new) grep -qx "$id" "$mru" || echo "$id" >>"$mru" ;;
              close)
                { grep -vx "$id" "$mru" || true; } >"$mru.tmp"
                mv "$mru.tmp" "$mru"
                ;;
            esac
          done
          ;;
        step)
          if [[ ! -e $cycle ]]; then
            # the list's order, limited to windows that still exist
            grep -Fx -f <(windows) "$mru" >"$snap" || true
            echo 0 >"$cycle"
          fi
          n=$(wc -l <"$snap")
          ((n >= 2)) || exit 0
          idx=$(<"$cycle")
          if [[ ''${2:-next} == prev ]]; then idx=$(((idx - 1 + n) % n)); else idx=$(((idx + 1) % n)); fi
          echo "$idx" >"$cycle"
          swaymsg -q "[con_id=$(sed -n "$((idx + 1))p" "$snap")] focus" || true
          ;;
        commit)
          [[ -e $cycle ]] || exit 0
          chosen=$(sed -n "$(($(<"$cycle") + 1))p" "$snap")
          # let the cycle's own focus events arrive (and be ignored) first
          sleep 0.2
          { echo "$chosen"; grep -vx "$chosen" "$snap" || true; } >"$mru"
          rm -f "$cycle"
          ;;
        *)
          echo "usage: sway-alttab daemon | step next|prev | commit" >&2
          exit 1
          ;;
      esac
    '';
  };

  # sway-keys — niri's hotkey overlay (Mod+Shift+/): every bind of the
  # config, in rofi.
  swayKeys = pkgs.writeShellApplication {
    name = "sway-keys";
    runtimeInputs = with pkgs; [
      gawk
      rofi
    ];
    text = ''
      awk '$1 == "bindsym" {
        i = 2
        while ($i ~ /^--/) i++
        key = $i
        sub(/\$mod/, "Mod", key); gsub(/Mod1/, "Alt", key)
        cmd = ""
        for (j = i + 1; j <= NF; j++) cmd = cmd (j > i + 1 ? " " : "") $j
        sub(/^exec /, "", cmd)
        printf "%-28s %s\n", key, cmd
      }' "''${XDG_CONFIG_HOME:-$HOME/.config}/sway/config" | rofi -dmenu -i -p keys -no-custom >/dev/null || true
    '';
  };
in
{
  environment.systemPackages = [
    swayWorkspace
    swayAlttab
    swayPreset
    screenshotSway
    swayKeys
  ];
}
