# Sway — i3-style tiling Wayland compositor, a second session in ly next to
# niri (the default). It spawns the same session stack (the `session` aspect,
# modules/desktop/session.nix), with swaybar + i3status-rust in place of
# waybar; this aspect owns the sway session itself and the helpers its
# config binds. Config: dotfiles/sway/config, translated from niri's.
{ flake, ... }:

{
  flake.modules.nixos.sway.imports = [
    ./_core.nix
    ./_scripts.nix
  ];
}
