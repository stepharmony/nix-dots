# Substitute guard: `nh os switch|boot|test|build` refuses to run when any
# package listed in `substituteOnly` (for the host being built) would have to
# be compiled locally instead of downloaded from a binary cache.
#
# Why: the cachyos kernel and its NVIDIA module come prebuilt from Chaotic's
# cache, but right after a `nix flake update` their CI may not have built the
# new revision yet, and nh would silently start a ~1h kernel compile.
#
# How: `programs.nh.package` is replaced by a wrapper around nh. Before the
# real nh runs, the wrapper evaluates the *target* config's `substituteOnly`
# list, dry-runs those derivations, and aborts with an explanation if any
# shows up under "will be built". Everything else passes straight through.
#
# Bypass once: NH_ALLOW_COMPILE=1 nh os switch
{ ... }:

{
  flake.modules.nixos.substitute-guard =
    {
      lib,
      pkgs,
      config,
      ...
    }:
    let
      guard = pkgs.writeShellApplication {
        name = "nh";
        runtimeInputs = [
          config.nix.package
          pkgs.coreutils
          pkgs.gnugrep
          pkgs.gnused
        ];
        text = ''
          real=${lib.getExe pkgs.nh}

          if [[ -n ''${NH_ALLOW_COMPILE:-} || $# -lt 2 || $1 != os ]] \
            || [[ ! $2 =~ ^(switch|boot|test|build)$ ]]; then
            exec "$real" "$@"
          fi

          # --- pick out what nh will build: flake, host, input overrides ---
          installable="" host="" update_all="" nonflake=""
          update_inputs=() overrides=() passthru=("$1" "$2")
          args=("''${@:3}")
          i=0
          while (( i < ''${#args[@]} )); do
            a=''${args[i]}
            case $a in
              --) passthru+=("''${args[@]:i}"); break ;;
              -H|--hostname) host=''${args[i+1]}; passthru+=("$a" "$host"); ((i+=2)); continue ;;
              --hostname=*) host=''${a#*=} ;;
              -u|--update) update_all=1; ((i+=1)); continue ;;
              -U|--update-input) update_inputs+=("''${args[i+1]}"); ((i+=2)); continue ;;
              --update-input=*) update_inputs+=("''${a#*=}"); ((i+=1)); continue ;;
              --override-input)
                overrides+=(--override-input "''${args[i+1]}" "''${args[i+2]}")
                passthru+=("''${args[@]:i:3}"); ((i+=3)); continue ;;
              --option) passthru+=("''${args[@]:i:3}"); ((i+=3)); continue ;;
              -f|--file|-E|--expr) nonflake=1 ;;
              -o|-d|-j|-I|-s|-e|--out-link|--diff|--max-jobs|--cores|--log-format|--builders|--include|--specialisation|--target-host|--build-host|--elevation-strategy)
                passthru+=("$a" "''${args[i+1]}"); ((i+=2)); continue ;;
              -*) ;;
              *) [[ -z $installable ]] && installable=$a ;;
            esac
            passthru+=("$a"); ((i+=1))
          done

          if [[ -n $nonflake ]]; then
            echo "nh guard: not a flake build (-f/-E), skipping the substitute check" >&2
            exec "$real" "$@"
          fi

          installable=''${installable:-''${NH_OS_FLAKE:-''${NH_FLAKE:-}}}
          if [[ -z $installable ]]; then exec "$real" "$@"; fi
          flake=''${installable%%#*}
          if [[ $installable == *#* && -z $host ]]; then
            host=''${installable#*#}
            host=''${host#nixosConfigurations.}
          fi
          host=''${host:-$(</proc/sys/kernel/hostname)}

          # -u/-U would update the lock *after* we checked the old one, so do
          # the update here and drop the flags before handing over to nh.
          if [[ -n $update_all ]]; then
            nix flake update --flake "$flake"
          elif (( ''${#update_inputs[@]} )); then
            nix flake update "''${update_inputs[@]}" --flake "$flake"
          fi

          # --- the check ---
          cfg="$flake#nixosConfigurations.\"$host\".config.substituteOnly"
          if ! drvs=$(nix eval --raw "''${overrides[@]}" "$cfg" \
              --apply 'ps: builtins.concatStringsSep " " (map (p: p.drvPath + "^*") ps)'); then
            echo "nh guard: could not evaluate $cfg (see above)" >&2
            exit 1
          fi
          read -ra drvs <<<"$drvs"
          if (( ''${#drvs[@]} == 0 )); then exec "$real" "''${passthru[@]}"; fi

          echo "nh guard: checking that ''${#drvs[@]} cache-only package(s) for $host will download..." >&2
          if ! out=$(nix build --dry-run --no-link "''${drvs[@]}" 2>&1); then
            echo "$out" >&2
            echo "nh guard: dry-run failed, refusing to continue" >&2
            exit 1
          fi
          built=$(sed -n '/will be built:/,/will be fetched\|will be copied/{/^  \/nix\/store/p}' <<<"$out")

          if [[ -n $built ]]; then
            cat >&2 <<EOF

          error: nh guard: refusing to $2 $host, it would COMPILE these locally:

          $built

          They are listed in \`substituteOnly\` for $host because they normally
          come prebuilt from a binary cache (cachyos kernel + NVIDIA module from
          Chaotic Nyx). They aren't cached for this flake.lock, usually because:
            - Chaotic's CI hasn't built this revision yet (common right after
              \`nix flake update\`): wait a few hours to a day and retry;
            - the \`chaotic\` input was made to follow our nixpkgs, or the
              kernel/NVIDIA packages were overridden, so the hashes no longer
              match their cache;
            - the cache was unreachable (offline?) during this check.

          Options:
            - keep the old chaotic pin:  git restore flake.lock
                (or: nix flake update nixpkgs  to bump only nixpkgs)
            - compile anyway, this once: NH_ALLOW_COMPILE=1 nh os $2 ...
          EOF
            exit 1
          fi

          exec "$real" "''${passthru[@]}"
        '';
      };
    in
    {
      options.substituteOnly = lib.mkOption {
        type = lib.types.listOf lib.types.package;
        default = [ ];
        description = ''
          Packages that must come from a binary cache. `nh os
          switch|boot|test|build` refuses to proceed if any of them would be
          built locally (see modules/substitute-guard.nix).
        '';
      };

      config.programs.nh.package = pkgs.symlinkJoin {
        name = "nh-substitute-guard-${pkgs.nh.version}";
        paths = [ pkgs.nh ];
        postBuild = ''
          rm "$out/bin/nh"
          ln -s ${lib.getExe guard} "$out/bin/nh"
        '';
        meta.mainProgram = "nh";
      };
    };
}
