# Host aspect: spectre — laptop (Intel CPU + iGPU, 32G swap, hibernation).
{ flake, ... }:

{
  flake.modules.nixos.host-spectre =
    {
      flake,
      pkgs,
      username,
      lib,
      ...
    }:
    {
      imports = [
        flake.modules.nixos.common
        flake.modules.nixos.users
        flake.modules.nixos.disk
        flake.modules.nixos.pipewire
        flake.modules.nixos.fonts
        flake.modules.nixos.desktop
        flake.modules.nixos.session
        flake.modules.nixos.niri
        flake.modules.nixos.sway
        flake.modules.nixos.specialisations
        flake.modules.nixos.umbriel-trial
        flake.modules.nixos.keymapper
        flake.modules.nixos.intel
        flake.modules.nixos.laptop
        flake.modules.nixos.gaming
        flake.modules.nixos.editing
        flake.modules.nixos.music
        flake.modules.nixos.study
        flake.modules.nixos.dev
        flake.modules.nixos.hdl
        flake.modules.nixos.embedded
        flake.modules.nixos.winpodx
        flake.modules.nixos.virtualisation
        flake.modules.nixos.bluetooth
      ];

      networking.hostName = "spectre";

      # Disk for disko (wipe/format target at install; the installed fstab
      # references partitions by-partuuid, so this never changes after).
      # Sanity-check on the machine before wiping: ls /dev/disk/by-id | grep SKHynix
      hostDisk = "/dev/disk/by-id/nvme-SKHynix_HFS001TEJ9X115N_AYCBN03291020BS3U";

      # Boot-menu / generation label (hostname-tagged; allowed chars
      # are [a-zA-Z0-9:_\.-]).
      system.nixos.label = "NixOS-spectre";

      # HiDPI: 3K panel — scale the Limine boot-menu font so it is readable
      # (Limine does not auto-detect DPI; ~"2x2" matches the CachyOS look).
      boot.loader.limine.style.graphicalTerminal.font.scale = "2x2";

      # Same for the text console, which is where ly (the greeter) and the
      # TTYs draw: Terminus 32px instead of the tiny 8x16 default. earlySetup
      # loads it in the initrd, so boot messages use it too.
      console = {
        font = "ter-v32n";
        packages = [ pkgs.terminus_font ];
        earlySetup = true;
      };

      # The 2026 LTS. Not _latest: 7.4 corrupts btrfs on some NVMe SSDs
      # (CachyOS/linux-cachyos#1263). Not 6.18: the volume was all or nothing.
      boot.kernelPackages = pkgs.linuxPackages_7_3;

      # Timezone default until automatic-timezoned overrides it via geoclue2.
      time.timeZone = lib.mkDefault "Europe/Bucharest";
      services.automatic-timezoned.enable = true;

      # Swapfile on the @swap subvolume (nodatacow); zswap is configured in
      # common.nix. 32G swap >= 32G RAM, so a full hibernation fits.
      #
      # Hibernation: the systemd initrd (the only initrd since nixpkgs removed
      # the scripted one, 2026-10) AUTO-detects the hibernation image — the
      # old-config, proven-working mode. Do NOT pin
      # boot.resumeDevice at the swapfile path: `resume=/swap/swapfile` makes
      # the initrd resolve a btrfs swapfile path it cannot see yet, which
      # stalls every boot at the display manager (spectre, 2026-09-07 — three
      # hung boots; bisection with noresume + unit masks proved it).
      swapDevices = [
        {
          device = "/swap/swapfile";
          size = 32 * 1024; # MiB -> 32G
        }
      ];

      users.users.${username}.extraGroups = [
        "networkmanager"
        "wheel"
      ];
    };
}
