final: prev: {
  # Bitwig Studio, hard-pinned to 6.1 (nixpkgs already renames their attrs
  # per major version — this reconstruction is immune), with a theming jar
  # slot: drop a modified bitwig.jar at ~/.config/bitwig/bitwig.jar and the
  # launcher bind-mounts it over the stock jar. See pkgs/bitwig/ and TIPS.md.
  bitwig-studio = final.callPackage ../pkgs/bitwig/package.nix { };

  # Skoll — video-to-picture sync CLAP + Bitwig extension, not in nixpkgs.
  # Built from source; deployed into ~/.clap etc. by music.nix. See pkgs/skoll/.
  skoll = final.callPackage ../pkgs/skoll/package.nix { };

  # Helium — Chromium-based browser, not in nixpkgs: the signed upstream
  # tarball, verified at build time. helium-update bumps it separately from
  # nixpkgs; each launch notifies when outdated. See pkgs/helium/.
  helium = final.callPackage ../pkgs/helium/package.nix { };
  helium-update = final.callPackage ../pkgs/helium/update.nix { };

  # OneClient — Polyfrost's Minecraft launcher, not in nixpkgs (#545530 is a
  # from-source build, stalled at 2.9.0). The upstream AppImage, wrapped;
  # oneclient-update bumps it. See pkgs/oneclient/.
  oneclient = final.callPackage ../pkgs/oneclient/package.nix { };
  oneclient-update = final.callPackage ../pkgs/oneclient/update.nix { };

  # Discord Phoenix — Discord's native Rust client, not in nixpkgs yet
  # (#600743, open). That PR's package cut down to stable/x86_64-linux;
  # discord-phoenix-update bumps it. See pkgs/discord-phoenix/.
  discord-phoenix = final.callPackage ../pkgs/discord-phoenix/package.nix { };
  discord-phoenix-update = final.callPackage ../pkgs/discord-phoenix/update.nix { };

  # Two keymapper fixes, neither upstream as of 5.8.3:
  # - X11: it ignored windows without _NET_WM_NAME, so Bitwig kept the previous
  #   window's layout. The class alone is enough.
  # - Without root, a new keyboard can't be opened until udev has set its group,
  #   and it never tried again. IN_ATTRIB reports that change.
  keymapper = prev.keymapper.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      substituteInPlace src/client/unix/FocusedWindowX11.cpp --replace-fail \
        'window_class.empty() || window_title.empty()' \
        'window_class.empty() && window_title.empty()'
      substituteInPlace src/server/unix/GrabbedDevicesLinux.cpp --replace-fail \
        'IN_CREATE | IN_DELETE' 'IN_CREATE | IN_DELETE | IN_ATTRIB'
    '';
  });

  # Obel Mono — monospaced font, not in nixpkgs; variable TTFs vendored.
  obel-mono = final.callPackage ../pkgs/obel-mono/package.nix { };
}
