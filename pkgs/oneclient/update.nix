# oneclient-update — moves pkgs/oneclient/source.json to the newest OneClient
# release, taking the AppImage's sha256 from GitHub's asset digest. Nothing
# else in the flake moves; `nh os switch` afterwards to install it.
{
  writeShellApplication,
  curl,
  jq,
}:
writeShellApplication {
  name = "oneclient-update";
  runtimeInputs = [
    curl
    jq
  ];
  text = ''
    repo=''${NH_OS_FLAKE:-$HOME/nix-dots}
    file=$repo/pkgs/oneclient/source.json
    current=$(jq -r .version "$file")

    # The OneLauncher repo tags launcher releases oneclient-<version>.
    # Release notes are long, so fetch fewer releases with more time. The
    # assignment (not a pipe) makes a cut-off download fail the script.
    releases=$(curl -fsS --max-time 60 \
      'https://api.github.com/repos/Polyfrost/OneLauncher/releases?per_page=8')
    release=$(jq 'map(select((.tag_name | startswith("oneclient-")) and (.prerelease | not) and (.draft | not))) | first' <<<"$releases")
    latest=$(jq -r '.tag_name // empty | ltrimstr("oneclient-")' <<<"$release")
    digest=$(jq -r --arg n "OneClient_''${latest}_linux_x86_64.AppImage" \
      '.assets[]? | select(.name == $n) | .digest' <<<"$release")
    if [[ -z $latest || $digest != sha256:* ]]; then
      echo "oneclient-update: could not read the latest release" >&2
      exit 1
    fi
    if [[ $latest == "$current" ]]; then
      echo "OneClient $current is up to date."
      exit 0
    fi

    jq -n --arg v "$latest" --arg h "''${digest#sha256:}" \
      '{version: $v, sha256: $h}' >"$file"
    echo "OneClient $current -> $latest written to $file; switch to install it."
  '';
}
