# Discord Phoenix — Discord's native (Rust/GPUI) desktop client, in Nitro early
# access. Not in nixpkgs yet: this is nixpkgs PR #600743 cut down to the
# stable channel on x86_64-linux. linux.nix is the PR's file unchanged; it runs
# Discord's prebuilt package in an FHS environment. discord-phoenix-update
# bumps source.json. Drop this directory once the PR is in nixos-unstable.
{
  lib,
  callPackage,
  fetchurl,
  commandLineArgs ? [ ],
  useFHSEnv ? true,
}:

let
  source = lib.importJSON ./source.json;
  pname = "discord-phoenix";
in
callPackage ./linux.nix {
  inherit commandLineArgs useFHSEnv;
  desktopName = "Discord Phoenix";
  launcher = "Discord";
  wrapperArgs = lib.concatMapStringsSep " " (
    arg: "--add-flag ${lib.escapeShellArg arg}"
  ) commandLineArgs;
  common = {
    inherit pname;
    inherit (source) version;
    src = fetchurl {
      inherit (source) url hash;
      name = "discord-phoenix-stable-${source.version}-x86_64-linux.distro";
    };
    passthru = { };
    meta = {
      description = "Discord's native desktop client (stable channel)";
      homepage = "https://discord.com/";
      license = lib.licenses.unfree;
      sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
      platforms = [ "x86_64-linux" ];
      mainProgram = pname;
    };
  };
}
