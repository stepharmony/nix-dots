# Host aspect: manus — desktop (AMD CPU + NVIDIA GPU, 8G swap, no hibernation).
{ flake, ... }:

{
  flake.modules.nixos.host-manus =
    {
      inputs,
      flake,
      pkgs,
      username,
      lib,
      config,
      ...
    }:
    {
      imports = [
        # Chaotic Nyx: wires the cachyos overlay + cache; provides the
        # cachyos kernel below (see TIPS.md "What will download vs. what
        # will compile").
        inputs.chaotic.nixosModules.default

        flake.modules.nixos.common
        flake.modules.nixos.users
        flake.modules.nixos.disk
        flake.modules.nixos.pipewire
        flake.modules.nixos.fonts
        flake.modules.nixos.desktop
        flake.modules.nixos.session
        flake.modules.nixos.niri
        flake.modules.nixos.specialisations
        flake.modules.nixos.umbriel-trial
        flake.modules.nixos.keymapper
        flake.modules.nixos.nvidia
        flake.modules.nixos.gaming
        flake.modules.nixos.music
        flake.modules.nixos.study
        flake.modules.nixos.dev
        flake.modules.nixos.hdl
        flake.modules.nixos.embedded
        flake.modules.nixos.winpodx
      ];

      networking.hostName = "manus"; # Define your hostname.

      # Disk for disko (wipe/format target at install; the installed fstab
      # references partitions by-partuuid, so this never changes after).
      hostDisk = "/dev/disk/by-id/nvme-KINGSTON_SNVS500G_50026B72828C5281";

      # Boot-menu / generation label (hostname-tagged; allowed chars
      # are [a-zA-Z0-9:_\.-]).
      system.nixos.label = "NixOS-manus";

      # Timezone default until automatic-timezoned overrides it via geoclue2
      # (same as spectre).
      time.timeZone = lib.mkDefault "Europe/Bucharest";
      services.automatic-timezoned.enable = true;

      # manus is wired-only, so geoclue's wifi source has nothing to scan and
      # automatic-timezoned never gets a location (the clock sat at UTC). Turn
      # on geoclue's IP source (BeaconDB's GeoIP fallback, city-level accuracy
      # is plenty for a timezone). The NixOS module can't express [ip], so
      # use a conf.d drop-in, which geoclue >= 2.7 merges over geoclue.conf.
      environment.etc."geoclue/conf.d/90-ip.conf".text = ''
        [ip]
        enable=true
        method=ichnaea
        url=https://api.beacondb.net/v1/geolocate
      '';

      # Redragon K709PLB-RGB-M (BY Tech 372e:105b): let the seat user open
      # its hidraw nodes so the WebHID configurator (launcher.redragonzone.com)
      # can talk to it; hidraw is root-only by default, so Chrome lists the
      # device but fails to open it. Must sort before 73-seat-late.rules for
      # uaccess to apply, so not services.udev.extraRules (99-local.rules).
      services.udev.packages = [
        (pkgs.writeTextDir "lib/udev/rules.d/70-redragon-hid.rules" ''
          KERNEL=="hidraw*", SUBSYSTEM=="hidraw", ATTRS{idVendor}=="372e", TAG+="uaccess"
        '')
      ];

      # Windows 11 (ReviOS) shares this NVMe and its ESP; it lives in the
      # partitions after disk-main-root. Never run disko destroy/format here.
      boot.loader.limine.extraEntries = ''
        /Windows
          protocol: efi
          path: boot():/EFI/Microsoft/Boot/bootmgfw.efi
      '';

      # CachyOS kernel from Chaotic Nyx; nvidia.nix's
      # `config.boot.kernelPackages.nvidiaPackages.latest` then resolves to
      # Chaotic's prebuilt open module, so both substitute instead of compiling.
      boot.kernelPackages = pkgs.linuxPackages_cachyos;

      # nh refuses to build manus if any of these would compile instead of
      # downloading (modules/substitute-guard.nix).
      substituteOnly = [
        config.boot.kernelPackages.kernel
        config.hardware.nvidia.package
        config.hardware.nvidia.package.open
      ];

      # Swapfile on the @swap subvolume (nodatacow); zswap is configured in
      # common.nix. No hibernation on this host on purpose: no
      # boot.resumeDevice is set. 8G is plenty for 16G RAM with zswap
      # compressing.
      swapDevices = [
        {
          device = "/swap/swapfile";
          size = 8 * 1024; # MiB -> 8G
        }
      ];

      users.users.${username}.extraGroups = [
        "networkmanager"
        "wheel"
      ];
    };
}
