# keymapper — Colemak-DH key remapping, one config for Linux and Windows:
#
#   systemd.services.keymapperd      grabs the keyboards, does the remapping
#   systemd.services.keymapper-login sends it the config for the login screen
#                                    and TTYs, while no session does
#   systemd.user.services.keymapper  per graphical session: sends it the config
#                                    and the focused window (niri, sway, X11)
#
# keymapperd takes one client at a time, so the session one stops
# keymapper-login and starts it again on logout. Shift+Esc+K stops keymapperd
# until it is started again.
# Config: dotfiles/keymapper/keymapper.conf (the xremap one is in dormant/).
{
  flake.modules.nixos.keymapper =
    {
      username,
      lib,
      pkgs,
      ...
    }:

    let
      client = "${lib.getExe' pkgs.keymapper "keymapper"} --no-tray --config /etc/keymapper.conf";
    in
    {
      hardware.uinput.enable = true;

      environment.systemPackages = [ pkgs.keymapper ];
      environment.etc."keymapper.conf".source = ../dotfiles/keymapper/keymapper.conf;

      systemd.services.keymapperd = {
        description = "keymapper daemon (Colemak-DH layout)";
        documentation = [ "https://github.com/houmain/keymapper" ];
        wantedBy = [ "multi-user.target" ];
        serviceConfig = {
          ExecStart = lib.getExe' pkgs.keymapper "keymapperd";
          # Device access without root.
          DynamicUser = true;
          SupplementaryGroups = [
            "input"
            "uinput"
          ];
          # Not "always": Shift+Esc+K exits cleanly and must stay stopped.
          Restart = "on-failure";
          RestartSec = 2;
        };
      };

      systemd.services.keymapper-login = {
        description = "keymapper without a session (login screen, TTYs)";
        wantedBy = [ "multi-user.target" ];
        after = [ "keymapperd.service" ];
        startLimitIntervalSec = 0;
        serviceConfig = {
          ExecStart = "${client} --no-notify";
          DynamicUser = true;
          Restart = "always";
          RestartSec = 2;
        };
      };

      # Lets the session client hand over, without a password.
      security.polkit.extraConfig = ''
        polkit.addRule(function (action, subject) {
          if (action.id == "org.freedesktop.systemd1.manage-units" &&
              action.lookup("unit") == "keymapper-login.service" &&
              subject.user == "${username}")
            return polkit.Result.YES;
        });
      '';

      systemd.user.services.keymapper = {
        description = "keymapper (config and focused window → keymapperd)";
        documentation = [ "https://github.com/houmain/keymapper" ];
        partOf = [ "graphical-session.target" ];
        after = [ "graphical-session.target" ];
        wantedBy = [ "graphical-session.target" ];
        startLimitIntervalSec = 0;
        serviceConfig = {
          # sway exports its display a few seconds after the target is up.
          ExecStartPre = pkgs.writeShellScript "keymapper-take-over" ''
            until systemctl --user show-environment | grep -qE '^(WAYLAND_)?DISPLAY='; do
              sleep 0.5
            done
            systemctl --no-ask-password stop keymapper-login.service
          '';
          ExecStart = client;
          ExecStopPost = "-systemctl --no-ask-password --no-block start keymapper-login.service";
          Restart = "always";
          RestartSec = 2;
        };
      };
    };
}
