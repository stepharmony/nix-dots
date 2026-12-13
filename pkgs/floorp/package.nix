# Floorp — Firefox fork (https://floorp.app/). nixpkgs dropped floorp-bin on
# 2026-12-04 (nixpkgs#594421: no committer maintaining a security-critical
# browser, updates lagging), so this is its derivation carried here, x86_64
# Linux only: the upstream release tarball, patchelf'd. Wrapped with
# wrapFirefox in overlays/default.nix.
#
# Updates are separate from nixpkgs: `floorp-update` (update.nix) writes the
# newest release into source.json.
{
  lib,
  stdenv,
  fetchurl,
  wrapGAppsHook3,
  autoPatchelfHook,
  alsa-lib,
  curl,
  dbus-glib,
  gtk3,
  libxtst,
  libva,
  pciutils,
  pipewire,
  adwaita-icon-theme,
  patchelfUnstable, # --no-clobber-old-sections
  writeText,
}:

let
  source = lib.importJSON ./source.json;
  policiesJson = writeText "floorp-policies.json" (
    builtins.toJSON { policies.DisableAppUpdate = true; }
  );
in
stdenv.mkDerivation (finalAttrs: {
  pname = "floorp-bin-unwrapped";
  inherit (source) version;

  src = fetchurl {
    url = "https://github.com/Floorp-Projects/Floorp/releases/download/v${finalAttrs.version}/floorp-linux-x86_64.tar.xz";
    inherit (source) sha256;
  };

  nativeBuildInputs = [
    wrapGAppsHook3
    autoPatchelfHook
    patchelfUnstable
  ];

  buildInputs = [
    gtk3
    adwaita-icon-theme
    alsa-lib
    dbus-glib
    libxtst
  ];

  runtimeDependencies = [
    curl
    pciutils
    libva.out
  ];

  appendRunpaths = [ "${pipewire}/lib" ];

  # Firefox uses "relrhack" to process relocations from a fixed offset
  patchelfFlags = [ "--no-clobber-old-sections" ];

  installPhase = ''
    runHook preInstall

    # updates come through source.json, so drop the built-in updater
    rm -v updater icons/updater.png updater.ini update-settings.ini

    mkdir -p "$out/lib" "$out/bin"
    cp -r . "$out/lib/floorp-bin-${finalAttrs.version}"
    ln -s "$out/lib/floorp-bin-${finalAttrs.version}/floorp" "$out/bin/floorp"

    # https://github.com/mozilla/policy-templates/blob/master/README.md
    mkdir -p "$out/lib/floorp-bin-${finalAttrs.version}/distribution"
    ln -s ${policiesJson} "$out/lib/floorp-bin-${finalAttrs.version}/distribution/policies.json"

    runHook postInstall
  '';

  passthru = {
    binaryName = "floorp";
    applicationName = "Floorp";
    libName = "floorp-bin-${finalAttrs.version}";
    withFFmpeg = true;
    withGSSAPI = true;
    inherit gtk3;
  };

  meta = {
    changelog = "https://blog.floorp.app/en/release/${finalAttrs.version}/";
    description = "Fork of Firefox that seeks balance between versatility, privacy and web openness";
    homepage = "https://floorp.app/";
    license = with lib.licenses; [
      mpl20
      mit
    ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "floorp";
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
  };
})
