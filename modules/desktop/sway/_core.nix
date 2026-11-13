# Sway session core: display-manager session, xdg portals (screencast via
# portal-wlr), sway-session.target and sway's own Xwayland for X11 apps —
# no xwayland-satellite here.
{ pkgs, ... }:

{
  programs.sway = {
    enable = true;
    # gdk-pixbuf's SVG loader in sway's environment: without it swaybar
    # can't draw tray icons that only ship as SVG (blueman, EasyEffects).
    wrapperFeatures.gtk = true;
    # Not the module's default extras (foot, wmenu, ...): the session stack
    # is already installed. i3status-rust feeds swaybar
    # (dotfiles/i3status-rust/config.toml).
    extraPackages = [ pkgs.i3status-rust ];
    # GTK and Qt apps follow the wallpaper palette, as under niri
    # (modules/desktop/session/_theming.nix). Exported before sway starts,
    # so everything it spawns inherits them.
    extraSessionCommands = ''
      export GTK_THEME=Matugen
      export QT_QPA_PLATFORMTHEME=qt6ct
    '';
  };
}
