# Study tools (both hosts): notes, typesetting, lectures. Programming
# tools live in dev.nix, VHDL/waveform tools in hdl.nix.
{ flake, ... }:

{
  flake.modules.nixos.study =
    {
      pkgs,
      lib,
      username,
      ...
    }:
    let
      # TUvpn needs --no-external-auth for its 2FA flow, which NetworkManager
      # can't pass — hence a CLI wrapper (per TU Wien's OpenConnect KB page).
      # Prompts for password, then the 6-digit MFA code. The username is read
      # from ~/.config/tuvpn/user if present (kept out of this public repo),
      # otherwise openconnect asks for it. Extra args pass through (e.g. -b).
      # Profile: TUVPN_PROFILE=2_Alles_getunnelt tuvpn to tunnel everything.
      tuvpn = pkgs.writeShellApplication {
        name = "tuvpn";
        text = ''
          user_file="''${XDG_CONFIG_HOME:-$HOME/.config}/tuvpn/user"
          args=(
            --useragent="AnyConnect OpenConnect"
            --no-external-auth
            --authgroup="''${TUVPN_PROFILE:-1_TU_getunnelt}"
          )
          if [[ -r $user_file ]]; then
            args+=(--user "$(<"$user_file")")
          fi
          exec sudo ${lib.getExe pkgs.openconnect} "''${args[@]}" "$@" vpn.tuwien.ac.at
        '';
      };

      # Claude Code for uni work: one memory folder inside the Obsidian vault,
      # so Obsidian Sync carries it to every device (default is per-machine and
      # per-folder). Also links the study-coach skill kept in the vault, and
      # keeps transcripts ~10 years instead of 30 days. Extra args pass
      # through (e.g. uni --resume).
      uni = pkgs.writeShellApplication {
        name = "uni";
        text = ''
          vault="$HOME/Documents/Ouroboros"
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
          cd "$vault"
          exec ${lib.getExe pkgs.claude-code} --settings \
            '{"autoMemoryDirectory":"~/Documents/Ouroboros/Meta/Claude","cleanupPeriodDays":3650}' "$@"
        '';
      };
    in
    {
      environment.systemPackages = with pkgs; [
        # 1.15.1 (unfree — covered by the global allowUnfree). Kept off
        # nixpkgs' electron_43: 43.8.3 (nixpkgs 2026-10-23) crashed in its own
        # renderer_init (web-frame.ts, "reading 'defineProperty'") and left a
        # blank window — Wayland and X11 alike; electron_44 works. Drop the
        # override once nixpkgs ships a fixed electron 43 (TIPS.md).
        (obsidian.override { electron_43 = electron_44; })
        typst # 0.15.1 — typesetting without texlive
        tinymist # 0.15.2 — typst LSP; helix ships built-in typst support
        # and auto-starts tinymist from PATH (hx --health typst)
        typstyle # 0.15.1 — typst formatter, for :format once wired in helix
        tectonic # 0.17.0 — full TeX engine, no texlive; fetches support
        # files from the network on first compile
        zoom-us
        anki-bin # 26.09.4 — official upstream build, ahead of the source-built `anki`
        focuswriter # 1.9.1 — fullscreen distraction-free plain-text writer
        tuvpn # TUvpn via openconnect, see above
        uni # Claude Code with the vault's shared memory, see above
      ];

      # The same memory for Claude Code started in the vault without `uni`:
      # Zed's agent panel (dev.nix) runs it through an adapter that can't take
      # uni's --settings. Obsidian Sync skips .claude, so each host needs this.
      # Transcript retention is per machine instead: cleanupPeriodDays in
      # ~/.claude/settings.json (not managed, Claude Code writes to it), as
      # any launch cleans up every project's transcripts.
      hjem.users.${username}.files."Documents/Ouroboros/.claude/settings.json".text = builtins.toJSON {
        autoMemoryDirectory = "~/Documents/Ouroboros/Meta/Claude";
      };
    };
}
