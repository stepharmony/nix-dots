# DORMANT — see package.nix. Paths below assume pkgs/floorp/ (re-enabled).
# floorp-update — moves pkgs/floorp/source.json to the newest Floorp release,
# taking the tarball's sha256 from GitHub's asset digest. Nothing else in the
# flake moves; `nh os switch` afterwards to install it.
{
  writeShellApplication,
  curl,
  jq,
}:
writeShellApplication {
  name = "floorp-update";
  runtimeInputs = [
    curl
    jq
  ];
  text = ''
    repo=''${NH_OS_FLAKE:-$HOME/nix-dots}
    file=$repo/pkgs/floorp/source.json
    current=$(jq -r .version "$file")

    release=$(curl -fsS --max-time 10 \
      https://api.github.com/repos/Floorp-Projects/Floorp/releases/latest)
    latest=$(jq -r '.tag_name | ltrimstr("v")' <<<"$release")
    digest=$(jq -r '.assets[] | select(.name == "floorp-linux-x86_64.tar.xz") | .digest' <<<"$release")
    if [[ -z $latest || $digest != sha256:* ]]; then
      echo "floorp-update: could not read the latest release" >&2
      exit 1
    fi
    if [[ $latest == "$current" ]]; then
      echo "Floorp $current is up to date."
      exit 0
    fi

    jq -n --arg v "$latest" --arg h "''${digest#sha256:}" \
      '{version: $v, sha256: $h}' >"$file"
    echo "Floorp $current -> $latest written to $file; switch to install it."
  '';
}
