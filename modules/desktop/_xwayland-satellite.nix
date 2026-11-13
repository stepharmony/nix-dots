# xwayland-satellite, pinned: runs X11 apps for the niri and sway sessions
# (each aspect starts it its own way). A function of pkgs, not a module —
# the `_` prefix keeps import-tree away from it.
#
# CONFIRMED PIN (2026-09-03): satellite 0.8.2's popup regression closes Steam
# dropdown menus instantly under Niri (satellite#468; 2026-09 Steam forum
# thread). 0.8.1 verified working. REMOVE this pin when nixpkgs ships a fixed
# satellite release — then revert to plain pkgs.xwayland-satellite and check
# Steam dropdowns in a Niri session before deleting this comment.
#
# cargoDeps is overridden (not cargoHash) because the vendor derivation is
# instantiated with the original hash before overrideAttrs can reach it.
pkgs:

let
  src = pkgs.fetchFromGitHub {
    owner = "Supreeeme";
    repo = "xwayland-satellite";
    tag = "v0.8.1";
    hash = "sha256-BUE41HjLIGPjq3U8VXPjf8asH8GaMI7FYdgrIHKFMXA=";
  };
in
pkgs.xwayland-satellite.overrideAttrs {
  version = "0.8.1";
  inherit src;
  cargoDeps = pkgs.rustPlatform.fetchCargoVendor {
    pname = "xwayland-satellite";
    version = "0.8.1";
    inherit src;
    hash = "sha256-16L6gsvze+m7XCJlOA1lsPNELE3D364ef2FTdkh0rVY=";
  };
}
