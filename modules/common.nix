# Shared base for the real machines, on top of base.nix. Hosts opt into
# further aspects (pipewire, desktop, niri, gaming, ...) in modules/hosts/.
{ flake, inputs, ... }:

{
  flake.modules.nixos.common =
    { pkgs, ... }:
    {
      imports = [
        flake.modules.nixos.base
        flake.modules.nixos.substitute-guard
      ];

      # Bootloader.
      boot.loader = {
        efi.canTouchEfiVariables = true;
        limine = {
          enable = true;
          # Keep the boot menu tidy: cap listed generations (limine submenus
          # group each generation + its specialisations).
          maxGenerations = 20;
        };
      };

      # zswap — shared by both hosts, both use a swapfile.
      # Verify after boot: cat /sys/module/zswap/parameters/{enabled,compressor,zpool}
      boot.kernelParams = [
        "zswap.enabled=1"
        "zswap.compressor=zstd" # efficient and modern
        "zswap.zpool=zsmalloc" # standard allocator
        "zswap.max_pool_percent=20"
      ];

      # Housekeeping borrowed from CachyOS-Settings.
      # zswap is a RAM cache in front of swap: reading one page at a time is
      # cheaper than the default read-ahead of 8 pages.
      boot.kernel.sysctl."vm.page-cluster" = 0;
      # Neither host uses the hardware watchdog; the module only adds wakeups.
      boot.blacklistedKernelModules = [
        "iTCO_wdt"
        "iTCO_vendor_support"
      ];
      # A hung service delays shutdown by 10 s, not the default 90 s.
      systemd.settings.Manager.DefaultTimeoutStopSec = "10s";
      # Stop user services right at logout, not 10 s later: after a quick
      # re-login goa-daemon was still tied to the old, dead keyring.
      services.logind.settings.Login.UserStopDelaySec = 0;
      # The journal and coredumps otherwise grow until a tenth of the disk.
      services.journald.settings.Journal.SystemMaxUse = "500M";
      systemd.coredump.settings.Coredump.MaxUse = "500M";

      # Enable networking
      networking.networkmanager.enable = true;
      networking.networkmanager.plugins = with pkgs; [
        networkmanager-openconnect
      ];

      # Electron/ozone apps run Wayland-native in Wayland sessions (niri).
      environment.sessionVariables.NIXOS_OZONE_WL = "1";

      # GSettings/dconf daemon — GTK apps persist settings through it in every
      # session. (Session-specific dconf defaults live in their aspects, e.g.
      # session/_theming.nix; keeping the daemon here is infrastructure only.)
      programs.dconf.enable = true;

      # chrony replaces systemd-timesyncd (module forces timesyncd off itself).
      # Defaults: NixOS pool servers, makestep, RTC drift tracking, NM online/offline dispatch.
      services.chrony.enable = true;

      # weekly TRIM — btrfs mounts use noatime, never discard
      services.fstrim.enable = true;

      # Enable CUPS to print documents.
      services.printing.enable = true;

      environment.systemPackages = with pkgs; [
        fastfetch
        tree
        micro
        steam-run
        # Under niri, Discord runs through XWayland: natively on Wayland it
        # comes up hugely oversized at spectre's fractional 1.75 scale (window
        # flips between over- and undersized; --disable-features=
        # WaylandFractionalScaleV1 doesn't help). Keyed on NIRI_SOCKET so any
        # other Wayland session keeps native Wayland. The flag lands after
        # the inner wrapper's --ozone-platform=wayland, and the last one wins.
        (symlinkJoin {
          name = "discord-niri-x11";
          paths = [
            (discord.override {
              # OpenASAR is behaving strangely, removed
              # until further notice
              # withOpenASAR = true;
              withVencord = true;
            })
          ];
          nativeBuildInputs = [ makeWrapper ];
          postBuild = ''
            for b in discord Discord; do
              wrapProgram $out/bin/$b --add-flags "\''${NIRI_SOCKET:+--ozone-platform=x11}"
            done
          '';
        })
        # Vencord-based client: unlike Discord in a browser, its screenshare
        # carries app/desktop audio on Linux (venmic). Native Wayland.
        vesktop
        # Discord's native Rust client (Nitro early access), trial; overlay
        # pkgs/discord-phoenix until nixpkgs#600743 lands. No Vencord here.
        discord-phoenix
        discord-phoenix-update
        inputs.floorp.packages.${pkgs.stdenv.hostPlatform.system}.default # flake input (Floorp-Nix)
        firefox
        helium # overlay: pkgs/helium (brave/brave-origin left nixpkgs)
        helium-update
        unrar
        google-chrome
        git
        gh
        ripgrep
        libqalculate
        btop
        rustdesk-flutter
        libreoffice-stable
        anydesk
        yt-dlp
        easyeffects
        qpdf
        qbittorrent
        openconnect
      ];

      services.udisks2.enable = true;
      services.mullvad-vpn.enable = true;
      services.mullvad-vpn.gui.enable = true;

      system.stateVersion = "26.05";
    };
}
