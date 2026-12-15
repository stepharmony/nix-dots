# OneClient — Polyfrost's open-source Minecraft launcher (https://polyfrost.org/projects/oneclient).
# Not in nixpkgs yet: nixpkgs#545530 builds it from source with Skia (a
# long C++ compile), stuck at 2.9.0. This wraps the official AppImage
# instead, x86_64 Linux only, so nothing compiles.
#
# The launcher downloads its own Java and starts Minecraft inside this FHS
# env, so the env carries the libraries Minecraft loads at runtime (the
# list nixpkgs' prismlauncher uses). Its self-updater is off: updates come
# through source.json, which `oneclient-update` (update.nix) bumps.
{
  lib,
  appimageTools,
  fetchurl,
  makeWrapper,
}:

let
  source = lib.importJSON ./source.json;
in
appimageTools.wrapType2 (finalAttrs: {
  pname = "oneclient";
  inherit (source) version;

  src = fetchurl {
    url = "https://github.com/Polyfrost/OneLauncher/releases/download/oneclient-${finalAttrs.version}/OneClient_${finalAttrs.version}_linux_x86_64.AppImage";
    inherit (source) sha256;
  };

  extraPkgs =
    pkgs: with pkgs; [
      # Minecraft natives
      glfw3-minecraft
      openal
      sdl3
      alsa-lib
      libjack2
      libpulseaudio
      pipewire
      libGL
      libx11
      libxcursor
      libxext
      libxrandr
      libxxf86vm
      wayland
      libdecor
      libxkbcommon
      udev # oshi
      vulkan-loader # VulkanMod's lwjgl
      flite # narrator
      gamemode.lib # the launcher's GameMode toggle
      libusb1 # controller mods
      # programs LWJGL shells out to
      pciutils
      xrandr
    ];

  nativeBuildInputs = [ makeWrapper ];

  extraInstallCommands = ''
    wrapProgram $out/bin/oneclient --set ONECLIENT_DISABLE_AUTOUPDATE 1
    ln -s $out/bin/oneclient $out/bin/oneclient_app
    install -Dm444 ${finalAttrs.contents}/oneclient_app.desktop -t $out/share/applications/
    install -Dm444 ${finalAttrs.contents}/oneclient_app.png -t $out/share/icons/hicolor/512x512/apps/
  '';

  meta = {
    description = "Open-source Minecraft launcher by Polyfrost";
    homepage = "https://polyfrost.org/projects/oneclient";
    changelog = "https://github.com/Polyfrost/OneLauncher/releases/tag/oneclient-${finalAttrs.version}";
    license = lib.licenses.gpl3Only;
    mainProgram = "oneclient";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
  };
})
