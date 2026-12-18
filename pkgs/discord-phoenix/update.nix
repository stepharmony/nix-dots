# discord-phoenix-update — moves pkgs/discord-phoenix/source.json to the newest
# stable Phoenix build, taking version, URL and sha256 from Discord's own update
# manifest (the same endpoint nixpkgs PR #600743's update.sh reads). Nothing
# else in the flake moves; `nh os switch` afterwards to install it.
{
  writeShellApplication,
  curl,
  jq,
}:
writeShellApplication {
  name = "discord-phoenix-update";
  runtimeInputs = [
    curl
    jq
  ];
  text = ''
    repo=''${NH_OS_FLAKE:-$HOME/nix-dots}
    file=$repo/pkgs/discord-phoenix/source.json
    current=$(jq -r .version "$file")

    manifest=$(curl -fsS --max-time 30 \
      'https://updates.discord.com/distributions/phoenix/manifests/latest?channel=stable&platform=linux&arch=x64')
    # Same checks as the nixpkgs updater: a standalone package with a sane
    # version and hash, served from the stable CDN (dl.discordapp.net is an
    # alias for the same file).
    new=$(jq -e '
      select(.required_modules == [])
      | .full
      | (.host_version | map(tostring) | join(".")) as $v
      | "/distro/phoenix/stable/linux/x64/\($v)/full.distro" as $path
      | select(.url == "https://stable.dl2.discordapp.net\($path)"
               or .url == "https://dl.discordapp.net\($path)")
      | select(.package_sha256 | test("\\A[0-9a-f]{64}\\z"))
      | {version: $v,
         url: "https://stable.dl2.discordapp.net\($path)",
         hash: ("sha256:" + .package_sha256)}' <<<"$manifest") || {
      echo "discord-phoenix-update: unexpected manifest from Discord" >&2
      exit 1
    }
    latest=$(jq -r .version <<<"$new")
    if [[ $latest == "$current" ]]; then
      echo "Discord Phoenix $current is up to date."
      exit 0
    fi

    printf '%s\n' "$new" >"$file"
    echo "Discord Phoenix $current -> $latest written to $file; switch to install it."
  '';
}
