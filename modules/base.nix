# What every host shares, WSL included: nix settings, locales, nh, eza. The parts
# that need real hardware (bootloader, zswap, NetworkManager, ...) are in
# common.nix, which imports this.
_:

{
  flake.modules.nixos.base =
    { username, pkgs, ... }:
    {
      # overlays/ pins packages ahead of nixpkgs (see overlays/README.md)
      nixpkgs.overlays = [
        (import ../overlays)
      ];

      # Allow unfree packages
      nixpkgs.config.allowUnfree = true;

      nix.settings = {
        experimental-features = [
          "nix-command"
          "flakes"
        ];
        # hardlink identical files in the store
        auto-optimise-store = true;
        # start GC when free space drops below min, delete until above max
        min-free = 10 * 1024 * 1024 * 1024; # 10G
        max-free = 50 * 1024 * 1024 * 1024; # 50G
      };

      # Select internationalisation properties.
      i18n.defaultLocale = "en_US.UTF-8";

      i18n.extraLocaleSettings = {
        LC_ADDRESS = "ro_RO.UTF-8";
        LC_IDENTIFICATION = "ro_RO.UTF-8";
        LC_MEASUREMENT = "ro_RO.UTF-8";
        LC_MONETARY = "ro_RO.UTF-8";
        LC_NAME = "ro_RO.UTF-8";
        LC_NUMERIC = "ro_RO.UTF-8";
        LC_PAPER = "ro_RO.UTF-8";
        LC_TELEPHONE = "ro_RO.UTF-8";
        LC_TIME = "ro_RO.UTF-8";
      };

      programs.nh = {
        enable = true;
        clean.enable = true;
        clean.extraArgs = "--keep-since 4d --keep 3";
        flake = "/home/${username}/nix-dots"; # sets NH_OS_FLAKE variable for you
      };

      # NixOS' own ll and l aliases call ls, so they use eza too.
      environment.systemPackages = [ pkgs.eza ];
      environment.shellAliases.ls = "eza --group-directories-first";
    };
}
