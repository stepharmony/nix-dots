# Niri session core: display-manager session, xdg portals, gnome-keyring, integrated
# xwayland, plus the pinned xwayland-satellite for X11 apps.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  # The pin and why it exists: ../_xwayland-satellite.nix.
  satellite = import ../_xwayland-satellite.nix pkgs;
in
{
  # Display-manager session, xdg portals (screencast via portal-gnome),
  # gnome-keyring, and niri's integrated xwayland for X11 apps. The nixpkgs
  # module mkDefaults the default session to niri.
  programs.niri.enable = true;

  # niri spawns xwayland-satellite on demand for X11 apps (Steam, Proton
  # games); the nixpkgs niri package does not depend on it — must be on
  # PATH ourselves. The satellite wrapper brings the real Xwayland along.
  environment.systemPackages = [ satellite ];
}
