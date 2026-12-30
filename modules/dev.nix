# Development tools (both hosts). C99/C11/C23 stack, recognized by helix
# out of the box (hx --health c): clangd LSP + lldb-dap debug adapter +
# built-in treesitter grammar.
#
# Also the FPGA side for a Digilent Nexys 4 DDR (Artix-7): Vivado is
# AMD's installer and not in nixpkgs, so `xilinx-fhs` gives it a normal
# FHS userland; openFPGALoader programs bitstreams without Vivado.
{ flake, ... }:

{
  flake.modules.nixos.dev =
    { pkgs, ... }:
    let
      # Run the Vivado installer and Vivado itself in here: `xilinx-fhs`,
      # then `source ~/Xilinx/2025.1/Vivado/settings64.sh && vivado`.
      xilinx-fhs = pkgs.buildFHSEnv {
        name = "xilinx-fhs";
        targetPkgs =
          p: with p; [
            ncurses5 # libtinfo.so.5
            ncurses # libtinfo.so.6
            zlib
            libxcrypt-legacy
            gtk3
            glib
            libx11
            libxext
            libxrender
            libxtst
            libxi
            libxft
            fontconfig
            freetype
            stdenv.cc.cc.lib
            gperf
            gcc # xelab compiles the simulation snapshot, wants /usr/bin/gcc
            binutils
            gnumake
            unzip
            procps
            util-linux # lscpu, which Vivado runs on its way out
            lsb-release
          ];
        # The env's linker cache misses libtinfo (symlinks into the store);
        # Vivado's Tcl dlopen fails without /usr/lib64 on the path.
        # Its Swing GUI stays a blank white window under niri's
        # xwayland-satellite without the non-reparenting hint.
        profile = ''
          export LD_LIBRARY_PATH=/usr/lib64:/usr/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
          export _JAVA_AWT_WM_NONREPARENTING=1
        '';
        runScript = "bash";
      };

      # `vivado [args]` from any shell: enters the env and sources the
      # settings itself. Calls the binary by path so it can't find itself.
      vivado = pkgs.writeShellScriptBin "vivado" ''
        v=$HOME/Xilinx/2025.1/Vivado
        exec ${xilinx-fhs}/bin/xilinx-fhs -c 'source "$1/settings64.sh" && shift && exec "$0/bin/vivado" "$@"' "$v" "$v" "$@"
      '';

      # Quartus Prime Lite pinned to 22.1std.2 (nixpkgs ships 25.1std): the
      # course's pre-compiled dbg_core.qxp partition only imports into the
      # version that produced it. nixpkgs' derivation with the version and
      # hashes swapped, Cyclone IV only (EP4CE115), no Questa (GHDL covers
      # simulation). Gives quartus, quartus_sh, quartus_pgm, … on PATH.
      quartusDevices = [ "Cyclone IV" ];
      quartus = pkgs.quartus-prime-lite.override {
        withQuesta = false;
        supportedDevices = quartusDevices;
        unwrapped =
          (pkgs.callPackage (pkgs.path + "/pkgs/by-name/qu/quartus-prime-lite/quartus.nix") {
            variant = "lite";
            withQuesta = false;
            supportedDevices = quartusDevices;
          }).overrideAttrs
            (old: {
              passthru = old.passthru // {
                version' = "22.1std.2.922";
                components.cyclone = "sha256-dvqRFakgWjsAAztGxIydIztzQnq4bRGRzc0GnGQZLDY=";
                installers."QuartusLiteSetup-22.1std.2.922-linux.run" =
                  "sha256-gxo8y1umP/mt3aKbrRl5WjwTH4/8/p2tNzYUtq4gHR0=";
              };
            });
      };
    in
    {
      environment.systemPackages = with pkgs; [
        helix # 25.07.1
        clang-tools # 21.1.8 — clangd (LSP), the recognizer
        simple-completion-language-server # helix snippets (dotfiles/helix/snippets)
        lldb # lldb-dap — helix's default C debug adapter
        gdb # alternative debugger, CLI workflow
        gcc # 15.3.0 — full C23 (-std=c23); C99/C11 of course
        gnumake # 4.4.1
        vscode # 1.142.0 — Microsoft's build (unfree, covered by the global
        # allowUnfree): the Marketplace and Microsoft-only extensions work
        zed-editor # 1.31.0 — command is `zeditor`; helix mode (dotfiles/zed)
        uv # Python projects: uv installs its own Pythons (see nix-ld below)
        claude-code
        nodejs-slim # 24.22.3 — the ponytail plugin runs `node` in its hooks and task ledger
        claude-agent-acp # 0.114.0 — Claude Code in zed's agent panel (dotfiles/zed)
        xilinx-fhs
        vivado
        openfpgaloader # program the Nexys 4 DDR without launching Vivado
        quartus # 22.1std.2 Lite, Cyclone IV E (see above)
        usbutils # lsusb, to check the board's FT2232 shows up
        shellcheck
      ];

      # Nexys 4 DDR's FT2232H JTAG (FTDI 0403:6010, Digilent 1443) for
      # Vivado's hw_server and openFPGALoader; the vendor cable-driver
      # installer doesn't work on NixOS.
      services.udev.extraRules = ''
        ATTRS{idVendor}=="0403", ATTRS{idProduct}=="6010", MODE="0666", TAG+="uaccess"
        ATTRS{idVendor}=="1443", MODE="0666", TAG+="uaccess"
      '';

      # uv's managed Pythons (python-build-standalone, what VS Code's Python
      # extension installs through uv) are generic Linux builds; nix-ld runs
      # them. Unlike a venv from nixpkgs' python3 they include tkinter.
      # Also enabled by music.nix for installers; the settings merge.
      programs.nix-ld.enable = true;

      # ~/.local/bin on PATH: where `uv tool install` puts its commands.
      environment.localBinInPath = true;
    };
}
