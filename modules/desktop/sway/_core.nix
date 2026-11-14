# Sway session core: display-manager session, xdg portals (screencast via
# portal-wlr), sway-session.target and, unless switched off, xwayland-satellite
# for X11 apps (programs.sway.xwaylandSatellite.enable).
{
  config,
  lib,
  pkgs,
  username,
  ...
}:

let
  cfg = config.programs.sway.xwaylandSatellite;

  # The pin and why it exists: ../_xwayland-satellite.nix.
  satellite = import ../_xwayland-satellite.nix pkgs;
in
{
  options.programs.sway.xwaylandSatellite.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = ''
      Run X11 apps in the sway session through xwayland-satellite, as niri
      does, instead of sway's built-in Xwayland. The built-in one has no HiDPI
      and sway stretches it, so at a fractional output scale (spectre's 1.75)
      every X11 window is blurry; satellite draws them at the panel's real
      resolution. Turn it off to go back to the built-in Xwayland. Takes
      effect at the next login: the session environment is fixed when sway
      starts.
    '';
  };

  config = lib.mkMerge [
    {
      programs.sway = {
        enable = true;
        # gdk-pixbuf's SVG loader in sway's environment: without it swaybar
        # can't draw tray icons that only ship as SVG (blueman, EasyEffects).
        wrapperFeatures.gtk = true;
        # Not the module's default extras (foot, wmenu, ...): the session stack
        # is already installed. i3status-rust feeds swaybar
        # (dotfiles/i3status-rust/config.toml).
        extraPackages = [
          pkgs.i3status-rust
          pkgs.swayr # Alt+Tab (dotfiles/swayr)
        ];
        # GTK and Qt apps follow the wallpaper palette, as under niri
        # (modules/desktop/session/_theming.nix). Exported before sway starts,
        # so everything it spawns inherits them.
        extraSessionCommands = ''
          export GTK_THEME=Matugen
          export QT_QPA_PLATFORMTHEME=qt6ct
        '';
      };

      # Included by dotfiles/sway/config: whether sway runs its own Xwayland
      # follows the option (sway's default is `xwayland enable`).
      hjem.users.${username}.xdg.config.files."sway/xwayland".text =
        if cfg.enable then
          ''
            # Generated (modules/desktop/sway/_core.nix): X11 apps go through
            # xwayland-satellite, so sway's own Xwayland stays off.
            xwayland disable
          ''
        else
          ''
            # Generated (modules/desktop/sway/_core.nix): sway's own Xwayland.
          '';

      # Screencasts (gpu-screen-recorder's portal capture, browsers, OBS) go
      # through xdg-desktop-portal-wlr. Left on its default it asks which output
      # to share with a chooser (slurp, wofi, ..., fuzzel) — none is installed, so
      # it failed with "no output found" and gsr's replay never started. `none`
      # shares an output without asking, which is also what a replay that starts
      # at login needs. Which one is up to the portal (the only one, normally).
      xdg.portal.wlr.settings.screencast.chooser_type = "none";
    }

    # The gcr ssh-agent (gnome-keyring's replacement for ssh-agent) publishes
    # SSH_AUTH_SOCK only into systemd's user environment. Niri runs as a
    # systemd service and inherits it; ly starts sway directly, so without
    # this every shell under sway has no agent and ssh/git ask for the key's
    # passphrase on each use. The path is the socket the agent unit listens on.
    (lib.mkIf config.services.gnome.gcr-ssh-agent.enable {
      programs.sway.extraSessionCommands = ''
        export SSH_AUTH_SOCK="$XDG_RUNTIME_DIR/gcr/ssh"
      '';
    })

    (lib.mkIf cfg.enable {
      programs.sway.extraSessionCommands = ''
        # X11 apps connect to xwayland-satellite below; sway's own Xwayland is
        # switched off in its config, so it no longer sets DISPLAY itself.
        export DISPLAY=:0
        # With DISPLAY set at startup wlroots assumes it is being run inside an
        # X11 session, opens that as a nested window and — nothing listening yet —
        # fails with "Failed to open xcb connection": sway exited and you were
        # logged straight out. Name the backends so it never guesses.
        export WLR_BACKENDS=drm,libinput
      '';

      # X11 apps (Steam, Proton games, Discord) through xwayland-satellite. The
      # sockets are up at once and Xwayland itself starts when the first X11
      # app connects. Started with the session target, after sway has exported
      # its environment.
      systemd.user.services.xwayland-satellite = {
        description = "xwayland-satellite (X11 apps in the sway session)";
        wantedBy = [ "sway-session.target" ];
        partOf = [ "sway-session.target" ];
        serviceConfig = {
          Type = "notify";
          ExecStart = "${lib.getExe satellite} :0";
          Restart = "on-failure";
          RestartSec = 1;
        };
      };
    })
  ];
}
