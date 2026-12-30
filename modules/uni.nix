# `uni`: Claude Code for uni work, with one memory folder inside the Obsidian
# vault, so Obsidian Sync carries it to every device (default is per-machine
# and per-folder). Also links the study-coach skill kept in the vault, and
# keeps transcripts ~10 years instead of 30 days. Extra args pass through
# (e.g. uni --resume).
#
# The vault is ~/Documents/Ouroboros. In WSL it's the one Obsidian syncs on
# Windows, in the Windows user's Documents. UNI_VAULT overrides both.
_:

{
  flake.modules.nixos.uni =
    { pkgs, lib, ... }:
    let
      uni = pkgs.writeShellApplication {
        name = "uni";
        runtimeInputs = [ pkgs.jq ];
        text = ''
          vault="''${UNI_VAULT:-}"
          if [[ -z $vault && -n ''${WSL_DISTRO_NAME:-} ]]; then
            # Ask Windows for the user folder: C:\Users\me -> /mnt/c/Users/me.
            # From /mnt/c, as cmd.exe can't start in a Linux folder.
            cmd=/mnt/c/Windows/System32/cmd.exe
            if [[ ! -e $cmd ]]; then
              echo "uni: the Windows drive isn't mounted at /mnt/c" >&2
              exit 1
            fi
            win=$(cd /mnt/c && "$cmd" /d /c 'echo %USERPROFILE%' 2>/dev/null </dev/null) || win=""
            win=''${win//$'\r'/}
            if [[ ! $win =~ ^[A-Za-z]:\\ ]]; then
              echo "uni: couldn't get the user folder from Windows; set UNI_VAULT to the vault" >&2
              exit 1
            fi
            drive=''${win:0:1}
            win=''${win:2}
            vault="/mnt/''${drive,,}''${win//\\//}/Documents/Ouroboros"
          fi
          vault="''${vault:-$HOME/Documents/Ouroboros}"

          if [[ ! -d $vault/Meta/Claude ]]; then
            echo "uni: $vault/Meta/Claude not found; let Obsidian sync first" >&2
            exit 1
          fi
          skill="$vault/Meta/Claude-skills/study-coach"
          link="$HOME/.claude/skills/study-coach"
          if [[ -d $skill && ! -e $link && ! -L $link ]]; then
            mkdir -p "$HOME/.claude/skills"
            ln -s "$skill" "$link"
          fi
          settings=$(jq -cn --arg dir "$vault/Meta/Claude" \
            '{autoMemoryDirectory: $dir, cleanupPeriodDays: 3650}')
          cd "$vault"
          exec ${lib.getExe pkgs.claude-code} --settings "$settings" "$@"
        '';
      };
    in
    {
      environment.systemPackages = [ uni ];
    };
}
