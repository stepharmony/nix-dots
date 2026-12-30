# Wayland session stack (niri, sway) — screen lock, idle management,
# polkit agent. swayidle reads the default ~/.config/swayidle/config
# (deployed by hjem); swaylock likewise via the lock binds.
{ pkgs, lib, ... }:

{
  environment.systemPackages = with pkgs; [
    swaylock
    swayidle
    # GUI polkit authentication agent — the Niri session has no DE to provide
    # one. Exposed under a stable name (spawned by config.kdl and qtile):
    # lxqt-policykit 2.4 moved the agent from libexec/polkit-lxqt-1-agent to
    # bin/lxqt-policykit-agent, which silently broke the old path.
    (pkgs.writeShellScriptBin "polkit-agent" ''
      exec ${lib.getExe' pkgs.lxqt.lxqt-policykit "lxqt-policykit-agent"}
    '')
    # monitors-power off|on|toggle — swayidle's idle timeout, for whichever
    # compositor runs it. niri wakes the monitors on any input by itself;
    # sway needs the `on` (swayidle's resume), and `toggle` for its
    # Mod+Shift+P (sway can't toggle all outputs at once).
    (pkgs.writeShellScriptBin "monitors-power" ''
      state=$1
      if [ -n "''${SWAYSOCK:-}" ]; then
        if [ "$state" = toggle ]; then
          if swaymsg -t get_outputs | ${lib.getExe pkgs.jq} -e 'any(.[]; .power)' >/dev/null; then state=off; else state=on; fi
        fi
        exec swaymsg "output * power $state"
      fi
      if [ -n "''${UMBRIEL_SOCKET:-}" ]; then
        exec umbriel msg "dpms-$state"
      fi
      exec niri msg action "power-$state-monitors"
    '')
  ];
}
