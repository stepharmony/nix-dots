# xremap — Colemak-DH key remapping, official multi-DE architecture:
#
#   systemd.services.xremap       (system, dedicated `xremap` user)
#     socket-variant daemon doing the actual remapping (evdev → uinput)
#
#   systemd.user.services.xremap-bridge  (per graphical session)
#     feeds the active window from the running DE to the system service,
#     so application filters work under niri, sway, XFCE and qtile. The bridge
#     binary variant must match the running DE — picked at start.
#
# Replaces the old user-service setup; TTYs and the ly greeter stay QWERTY.
# Config: dotfiles/xremap/colemak-dh.yml (Graphite/Semimak in dormant/, the old
# keyd/kanata experiments in git history). Alt+Esc toggles Colemak-DH/QWERTY
# via xremap's native set_mode — config-internal, works in every DE and on
# TTYs; every boot re-seeds Colemak-DH (mode state lives only in the daemon).
{ flake, ... }:

{
  flake.modules.nixos.xremap =
    {
      username,
      config,
      lib,
      pkgs,
      ...
    }:

    let
      xremapNiri = pkgs.xremap.passthru.niri;
      xremapWlroots = pkgs.xremap.passthru.wlroots;
      xremapX11 = pkgs.xremap.passthru.x11;
      xremapSocket = pkgs.xremap.passthru.socket;

      # The bridge variant must match the running DE; detect from the session env.
      # niri first, sway (wlroots) before X11 since it sets DISPLAY too, the
      # generic X11 (wmctrl) bridge for xfce/qtile/anything with a display —
      # and a graceful idle when nothing is supported, instead of
      # crash-looping (Restart = always, no start limit). The wlroots bridge
      # is only pulled in where sway is enabled.
      #
      # sway: NixOS' fake graphical-session target (for sessions that don't
      # start graphical-session.target themselves) brings this unit up before
      # sway has exported anything — SWAYSOCK only reaches systemd with sway's
      # own `systemctl --user import-environment` a couple of seconds later.
      # Picking at that moment idled the bridge for the whole session, so
      # games never got QWERTY. Wait for the variables in the manager's
      # environment instead (30 s at most); niri and the X11 sessions
      # already have theirs and skip the wait.
      bridgeWrapper = pkgs.writeShellScriptBin "xremap-bridge" ''
        if [ -z "$NIRI_SOCKET$SWAYSOCK$DISPLAY" ]; then
          for _ in {1..60}; do
            while IFS= read -r line; do
              case $line in
                NIRI_SOCKET=* | SWAYSOCK=* | WAYLAND_DISPLAY=* | DISPLAY=* | XDG_CURRENT_DESKTOP=*) export "$line" ;;
              esac
            done < <(${config.systemd.package}/bin/systemctl --user show-environment)
            [ -n "$NIRI_SOCKET$SWAYSOCK$DISPLAY" ] && break
            ${pkgs.coreutils}/bin/sleep 0.5
          done
        fi
        if [ "$XDG_CURRENT_DESKTOP" = "niri" ] || [ -n "$NIRI_SOCKET" ]; then
          exec ${xremapNiri}/bin/xremap --bridge
        fi
        ${lib.optionalString config.programs.sway.enable ''
          if [ -n "$SWAYSOCK" ]; then
            exec ${xremapWlroots}/bin/xremap --bridge
          fi
        ''}
        if [ -n "$DISPLAY" ]; then
          exec ${xremapX11}/bin/xremap --bridge
        fi
        exec sleep infinity
      '';

      configFile = builtins.readFile ../dotfiles/xremap/colemak-dh.yml;
    in
    {
      hardware.uinput.enable = true;

      # /dev/input/event* → input group; /dev/uinput → uinput group.
      # Only the dedicated system user needs device access — not the desktop user.
      services.udev.extraRules = ''
        KERNEL=="uinput", MODE="0660", GROUP="input"
      '';

      users.users.xremap = {
        isSystemUser = true;
        group = "xremap";
        extraGroups = [
          "input"
          "uinput"
        ];
        description = "xremap key remapper daemon";
      };
      users.groups.xremap = { };
      users.groups."xremap-${username}" = { };

      # The desktop user only needs socket access — no device access.
      users.users.${username}.extraGroups = [ "xremap-${username}" ];

      environment.etc."xremap/config.yml".source = ../dotfiles/xremap/colemak-dh.yml;

      systemd.services.xremap = {
        description = "xremap key remapper (Colemak-DH layout)";
        documentation = [ "https://github.com/xremap/xremap/blob/master/doc/running_as_system_service.md" ];
        wantedBy = [ "multi-user.target" ];
        after = [ "systemd-udevd.service" ];
        serviceConfig = {
          User = "xremap";
          Group = "xremap";
          SupplementaryGroups = [
            "input"
            "uinput"
            "xremap-${username}"
          ];
          ExecStart = "${xremapSocket}/bin/xremap --watch=device /etc/xremap/config.yml";
          # per-user socket dir, writable by the bridge (xremap-rykard group)
          RuntimeDirectory = "xremap";
          RuntimeDirectoryMode = "0755";
          RuntimeDirectoryPreserve = true;
          ExecStartPre =
            "+"
            + (pkgs.writeShellScript "xremap-socket-dir" ''
              install --directory --mode 2770 --owner xremap --group xremap-${username} \
                "/run/xremap/$(id -u ${username})"
            '').outPath;
          Restart = "always";
          RestartSec = 2;
        };
        # restart the daemon whenever the layout file changes
        restartTriggers = [ (builtins.hashString "sha256" configFile) ];
      };

      systemd.user.services.xremap-bridge = {
        description = "xremap bridge (active window → system xremap)";
        documentation = [ "https://github.com/xremap/xremap/blob/master/doc/running_as_system_service.md" ];
        partOf = [ "graphical-session.target" ];
        after = [ "graphical-session.target" ];
        wantedBy = [ "graphical-session.target" ];
        serviceConfig = {
          ExecStart = "${bridgeWrapper}/bin/xremap-bridge";
          Restart = "always";
          RestartSec = 1;
          # the DBus/session may not be ready right at login — retry quietly
          StartLimitBurst = 0;
        };
      };
    };
}
