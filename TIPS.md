# Tips & Tricks

A grab-bag of Nix/NixOS commands that come in handy day to day with this
config. Most examples assume you are in `/home/rykard/nix-dots`.

## What will download vs. what will compile

Before a rebuild, check what the new closure actually needs. Anything not
available on a substituter (`cache.nixos.org`, Chaotic's cache) gets compiled
locally.

```bash
# dry-run the build: shows "this derivation will be built" (compile)
# vs "these N paths will be copied" (download)
nixos-rebuild dry-build --flake .#manus

# same idea, whole host closure from this flake
nix build --dry-run .#nixosConfigurations.manus.config.system.build.toplevel
```

Why `nvidia_cachyos` (Chaotic Nyx) can trigger needless compiling: the NVIDIA
driver must exist in Chaotic's cache for the *exact kernel build* you pair it
with. `nvidiaPackages.latest` built against nixpkgs `linuxPackages_latest`
rarely matches their cache — pairing Chaotic's own `linuxPackages_cachyos`
kernel with `nvidia_cachyos` is what makes everything substitute.

## Store forensics

```bash
# total closure size of the running system
nix path-info -Sh /run/current-system

# biggest things in the closure (top 25)
nix path-info -rSh /run/current-system | sort -k2 -h | tail -25

# why does package X exist in my closure? (prints the dependency chain)
nix why-depends /run/current-system "$(nix eval --raw nixpkgs#mesa)"

# what changed between the running system and a freshly built ./result
nix store diff-closures /run/current-system ./result
```

## Nix store maintenance

```bash
# one-time sweep: hardlink all duplicate store paths
# (auto-optimise-store only covers paths added after it was enabled)
nix-store --optimise

# see real per-filetype compression ratios on the btrfs store
sudo nix run nixpkgs#compsize -- /nix
```

Auto-GC is configured via `min-free`/`max-free` in common.nix: the daemon starts
GC when free space on `/nix` drops below 10G and deletes until it exceeds 50G —
a safety net between scheduled `nh clean` runs. `compress-force=zstd` on the
`@nix` subvolume was considered and skipped: the heuristic already compresses
the compressible majority, forcing it costs CPU on every rebuild for
single-digit gains.

### GC gotchas (learned 2026-09-07)

**Symlinks in `/tmp` are indirect GC roots.** Every symlink under `/tmp` that
resolves into the store (session scratch files, eval-gate snapshots, `nh`'s
`result` links in `/tmp/nh-os*/`) pins its target closure — `nix-collect-garbage
-d` then frees *nothing* even with all generations deleted, and the freed bytes
only appear once the symlinks are gone. Diagnose before blaming the GC:

```bash
# who keeps this path alive? (dangling ones are auto-cleaned on query)
nix-store --query --roots /nix/store/<path>

# all indirect roots, and what still blocks deletion
ls /nix/var/nix/gcroots/auto/
nix-store --gc --print-roots | grep -v profiles
```

Then delete the stale `/tmp` symlinks and re-run `nix-collect-garbage`.

**GC never touches boot entries.** Old Limine entries + their kernel dirs are
pruned by the bootloader installer, which runs on any `switch` — or without a
rebuild via:

```bash
sudo /nix/var/nix/profiles/system/bin/switch-to-configuration boot
```

## Custom packages & overlays

The `overlays/` and `pkgs/` directories exist for pinning a package ahead of
nixpkgs. `modules/common.nix` applies them to every host:

```nix
nixpkgs.overlays = [ (import ../overlays) ];
```

`overlays/default.nix` composes all overlays; each overlay pulls a custom
expression from `pkgs/<name>/package.nix` via `final.callPackage`. Any
reference to that package (e.g. `bitwig-studio` in music.nix) then resolves to
the pinned version, on both hosts.

**Recipe — bump a package ahead of nixpkgs:**

1. Check whether nixpkgs master already packages the version:
   `https://github.com/NixOS/nixpkgs/blob/master/pkgs/by-name/<x>/<name>/package.nix`
2. Copy that expression into `pkgs/<name>/package.nix` (drop the
   `nix-update-script` passthru — it only makes sense inside nixpkgs).
3. If master hasn't packaged it yet, copy the unstable expression and bump
   `version` + `src.hash` yourself.
4. If the hash doesn't verify, set `hash = lib.fakeHash;` temporarily, build
   once, and take the correct hash from the error output.
5. Wire it up in `overlays/default.nix` and verify:
   ```bash
   nix eval .#nixosConfigurations.manus.pkgs.<name>.version   # want the new version
   nix eval .#nixosConfigurations.spectre.pkgs.<name>.version
   ```

**Is the overlay still needed?** Compare the channel against your pin:

```bash
nix eval nixpkgs#bitwig-studio.version        # what nixos-unstable ships
nix eval .#nixosConfigurations.manus.pkgs.bitwig-studio.version  # what you pin
```

Once the channel reports a version >= your pin, the overlay is redundant.

**How to delete one:**

1. Remove the entry from `overlays/default.nix` (or the whole overlay file if
   it was the only one). Move `pkgs/<name>/` to `pkgs/dormant/<name>/` if the
   expression is worth keeping as a reference (the formatter keeps it valid),
   or delete it outright if not.
2. `nh os switch` — the nixpkgs version takes over again.
3. Leaving a stale overlay in place is harmless at first but will silently
   shadow future nixpkgs updates, so don't forget this step.

## Everyday loop

```bash
nh os switch                # rebuild + switch, host auto-detected from hostname
nix fmt                     # format all nix files
nix flake update            # bump all inputs
nix flake update nixpkgs    # bump just one input
nix flake check             # evaluate everything, catch errors early
```

## One-off tools without polluting the config

```bash
nix shell nixpkgs#nixfmt -c nixfmt --check modules/common.nix
nix run nixpkgs#hello
```

## Specialisations (Wayland / X11 boot entries)

The default (base) boot *is* the Wayland system; the `x11` specialization
appears as a Limine sub-\[entry] — a `Generation N` submenu holds the
`Default` (Wayland) + `X11` entries. Each specialization writes its name
to `/etc/specialisation`, which **nh ≥ 4.4 reads**: from inside a
specialization, `nh os switch` activates *that* specialization (and diffs it
against itself) instead of bouncing you to the base system. Without the
marker file, nh does the base — the gotcha this prevents:

```bash
# inside the x11 boot: rebuild + activate the x11 specialization in place
nh os switch

# manual equivalent (if the marker is ever missing):
sudo /nix/var/nix/profiles/system/specialisation/x11/bin/switch-to-configuration switch
```

To make x11 the *persistent* default instead of a boot entry, flip the host
aspect (import `x11` instead of `desktop` + `niri` in `modules/hosts/*.nix`).

## Generations and rollback

```bash
# list system generations
nix-env --list-generations --profile /nix/var/nix/profiles/system

# roll back (old generations are also selectable from the Limine menu)
sudo nixos-rebuild test --rollback    # switch back now, new gen stays default
sudo nixos-rebuild switch --rollback  # switch back AND make it the default

# garbage collection (nh clean already runs on a schedule; full manual clean:)
nix-collect-garbage -d
```

## Testing without touching the running system

```bash
# build but don't activate
nixos-rebuild build --flake .#manus

# evaluate only — catches merge conflicts and typos fast, builds nothing
nix eval .#nixosConfigurations.manus.config.system.build.toplevel.drvPath

# arbitrary config queries — great for "does host X have Y enabled?"
nix eval .#nixosConfigurations.spectre.config.programs.steam.enable
nix eval .#nixosConfigurations.spectre.config.boot.kernelPackages.kernel.version

# build a bootable VM of a host to test without touching real hardware
nixos-rebuild build-vm --flake .#manus
```

## Machine-specific checks

### Time (chrony / automatic-timezoned)

```bash
timedatectl              # NTP service should show chronyd; current timezone
chronyc tracking         # offset, drift, which server is being used
chronyc sources -v       # all configured servers and their reach/state
systemctl status automatic-timezoned   # spectre only: geoclue2 timezone daemon
journalctl -u automatic-timezoned -u geoclue   # spectre only: why geolocation failed
```

### Swap / zswap / hibernation

```bash
swapon --show                                              # manus: 8G, spectre: 32G
cat /sys/module/zswap/parameters/{enabled,compressor,zpool} # expect Y, zstd, zsmalloc
cat /sys/power/state                                       # spectre must list "disk"
systemctl hibernate                                        # spectre only
```

### Laptop power (spectre)

All in `modules/hardware/laptop.nix`. Automatic:

- **auto-cpufreq**: `powersave` governor on AC *and* battery (intel_pstate's
  powersave is dynamic, it still boosts). EPP `balance_performance` on AC,
  `balance_power` on battery. The old `performance` governor on AC pinned
  clocks high, left the charger little headroom under load (slow charging)
  and made every EPP write fail with EBUSY.
- **Lenovo platform profile** (firmware power limits + fans): `balanced` on
  AC, `low-power` on battery, set only on plug/unplug.
- **thermald** (Intel thermal daemon, recommended on Meteor Lake).
- **Refresh rate** (niri and qtile): `refresh-rate watch` sets 120 Hz on AC and
  60 Hz on battery. auto-cpufreq can't do this, it never touches the display.

Manual (each sticks until the next plug/unplug):

```bash
power-mode toggle      # performance <-> balanced/low-power (bar click, Mod+Alt+P)
refresh-rate toggle    # 60 <-> 120 Hz (bar click, Mod+Alt+R); also 60 / 120 / status
battery-cap on|off     # Lenovo conservation mode: stop charging at ~80% (status: no arg)
cat /sys/firmware/acpi/platform_profile        # current profile
cat /sys/class/power_supply/BAT0/power_now      # battery draw in µW
journalctl -u auto-cpufreq -b | grep -c busy   # should be 0
```

`power-mode` and `battery-cap` write sysfs through one root helper
(`laptop-sysfs`, fixed arguments only) with a NOPASSWD sudo rule.

### xremap (Graphite layout, graphical session only)

Two units, official multi-DE architecture:

```bash
systemctl status xremap               # system daemon (dedicated `xremap` user)
systemctl --user status xremap-bridge # per-session bridge (kde/niri variant, auto-picked)
journalctl -u xremap -f               # daemon log
journalctl --user -u xremap-bridge -f # bridge log; "application: <class>" lines
```

If either fails, keys pass through unremapped (QWERTY) — nothing breaks.
Heads-up from the first activation: adding groups to an already-running
session requires a **full reboot**, not just re-login.

### Graphite ⇄ QWERTY toggle (Alt+Esc)

`Alt+Esc` flips the whole machine between Graphite and QWERTY via xremap's
native `set_mode` (two mode-scoped keymap blocks in
`dotfiles/xremap/graphite.yml`). It executes in-process — instant, no
daemon restart — and because the daemon is system-wide it works in every
graphical session **and on TTYs**. Games-to-QWERTY stays app-gated
independently: in QWERTY mode everything is QWERTY anyway, and the graphite
punctuation remaps sleep with the rest.

- Semimak-JQX (JQC with b and j swapped; Graphite punctuation, two vowel
  columns swapped, Angle Mod) is a
  third mode: `Alt+Shift+Esc` flips Graphite or QWERTY → Semimak, and
  Semimak → Graphite. `Alt+Esc` from Semimak goes to QWERTY. Window-manager
  binds see the layout's letters, so letter binds (Mod+T and the like) move
  to different physical keys in this mode.
- Reset: every boot / daemon restart re-seeds Graphite (mode state lives
  only in the daemon) — a friend's session can't outlive a reboot.
- Chord customization: change `Alt-KEY_ESC` in **both** `to-qwerty` and
  `to-graphite` blocks. The chord is swallowed at evdev level, so no DE
  window-cycle binding can collide with it.
- Upstream quirk (why the toggle is `set_mode`, not a script): in the
  socket-variant daemon, the `launch` action matches but the queued command
  is never executed. Traced with `RUST_LOG=debug` (2026-09-05) — worth
  filing against https://github.com/xremap/xremap/issues.
- Future layout work (adaptive swaps, SFB fixes) is sketched in
  `dotfiles/xremap/IDEAS.md` — feasible with xremap's nested remaps whenever
  Graphite's actual weaknesses are known.

### Remap specific apps (games) to QWERTY

Already wired in `dotfiles/xremap/graphite.yml`: a `shared: games: &games`
list, an app-gated QWERTY identity modmap (first block — xremap uses the first
matching definition), and the shifted-punctuation keymap excluded via
`not: *games`. Making another app QWERTY is a four-step loop:

**1. Detect** — tail the live log, focus the app you care about, read the
`application:` line (the `window:` line above it is the title, the class is what you match on):

```bash
journalctl --user -u xremap-bridge -f | grep "application:"
# window: Momentum Mod - DX11       (the caption)
# application: steam_app_1802710    (the class — match on this)
```

**2. Decide** — real-world casebook from the config's first week:

| class | verdict | why |
|---|---|---|
| `steam_app_1802710` | add (already covered) | Steam game window |
| `steam_app_default` | add (already covered) | umu/faugus game with unset `GAMEID` — the regex catches it too |
| `steam` | **don't** | the Steam client itself — you type in it, keep Graphite |
| `faugus-launcher` | **don't** | launcher GUI, same reasoning |
| `zenity` | **don't blanket-add** | generic dialog toolkit; protonfixes uses it but so does half the desktop |
| `steam_proton` | **don't** (yet) | empty-caption launch-transition shells, nothing to type |

Rule of thumb: revert *game windows*, keep *anything you read or type in*.

**3. Add** — exact names or `/regex/` in `dotfiles/xremap/graphite.yml`:

```yaml
shared:
  games: &games
    - /steam_app_/
    - /umu_/
    - Cyberpunk2077.exe
```

(YAML anchors must live under `shared:` — xremap rejects unknown top-level
fields.)

To keep one game that the wildcard catches on Graphite (or Semimak), add its
class to `own_layout` in the same `shared:` block instead, as a `/^...$/`
regex so `steam_app_3450` can't also match `steam_app_34500`. Those apps get
the active layout through the `own-layout-*` blocks, which sit before the
QWERTY one (xremap ignores `not` when a block also has `only`, so exceptions
have to work by order).

**4. Apply + verify** — `systemctl --user restart xremap` (or let the switch
trigger do it), refocus the app, type-test, and confirm the journal shows the
class as expected.

Optional quality-of-life: wire a reload combo so YAML tweaks don't need a
restart at all:

```yaml
keymap:
  - remap:
      F9: { action: reload }
```

## Tiling sessions: default apps + wallpaper theming (niri, qtile)

XFCE keeps its own apps and look; everything here applies only in niri and
qtile.

- **Default apps**: kitty, Thunar, zathura, imv,
  mpv, xarchiver, Floorp for links. Set per session in
  `dotfiles/xdg/tiling-mimeapps.list`, deployed as `niri-mimeapps.list` and
  `qtile-mimeapps.list`. XDG only reads those when `XDG_CURRENT_DESKTOP`
  matches, and qtile's config.py sets it, because its xsession doesn't.
- **Wallpaper → palette**:
  - `wallpaper <image>`, or `wallpaper-pick` (`Mod+W` in both sessions: a
    rofi thumbnail grid of `~/Pictures/Wallpapers`). This runs matugen, which
    renders `dotfiles/matugen/templates/*` into colour files next to each
    hjem-managed config (`colors.kdl`, `colors.css`, `colors.rasi`, ...),
    and those configs include them.
  - The running bar, notifications, kitty and qtile reload. niri reloads by
    itself. GTK/Qt apps that are already open need a restart.
  - The current wallpaper is a symlink at `~/.local/state/wallpaper/current`.
  - The `wallpaper-init` user unit seeds the palette at login, from the repo's
    default wallpaper, and again after a switch that changes the templates.
    Run `wallpaper init` once by hand right after such a switch.
- **GTK / Qt**: niri (`environment {}`) and qtile (`os.environ`) set:
  - `GTK_THEME=Matugen`: a generated adw-gtk3-dark override in
    `~/.local/share/themes/Matugen`.
  - `QT_QPA_PLATFORMTHEME=qt6ct`: Fusion plus a generated colour scheme.
    `qt6ct.conf` is hjem-managed, so the qt6ct GUI can't save changes.

  libadwaita (GTK4) apps ignore `GTK_THEME`; they take the palette from the
  generated `~/.config/gtk-4.0/gtk.css` instead, in every session (dark
  variant via the dconf `color-scheme` default). Restart them to pick up a
  new wallpaper.
- **Generated, not in the repo**: `~/.config/swaylock/config` (swaylock has no
  include) and the i3lock colour. To change the lock screen, edit the
  template.

## Calendar (GNOME Calendar, Google)

`modules/desktop/session/_calendar.nix`. One-time setup: run
`gnome-online-accounts-gtk`, add the Google account (calendar only is
enough), then open GNOME Calendar — clicking waybar's clock does that.

- Sync and storage are evolution-data-server's; the sign-in token sits in
  gnome-keyring (same login keyring in niri, qtile and XFCE).
- Reminders come from `evolution-alarm-notify` as normal notifications:
  niri starts its user unit (`systemctl --user status evolution-alarm-notify`),
  qtile runs `calendar-reminders`, XFCE uses the XDG autostart entry.

## Virtual machines (virt-manager)

`modules/virtualisation.nix` (spectre). A VirtualBox `.vdi` runs best converted
to qcow2, QEMU's native format; the original stays untouched:

```bash
qemu-img convert -p -f vdi -O qcow2 disk.vdi disk.qcow2
```

Then in virt-manager: New VM → "Import existing disk image". The VM's boot
firmware must match the guest's (BIOS or UEFI, under "Customize configuration
before install" → Overview → Firmware). The network starts with
`sudo virsh net-start default` (`net-autostart default` keeps it on at boot).

## Sticky windows (niri)

`modules/desktop/session/_sticky.nix`. Mod+P marks the focused window: it is
floated and follows you to every workspace you switch to (`niri-sticky watch`,
spawned at startup). Waybar shows 󰐃 next to the workspaces while a sticky
window is focused; Mod+P again, or a click on the pin, unmarks it. niri has
no sticky option of its own and can't recolour one window's border from a
script, hence the bar icon.

## Icon theming landmines (hicolor index / GTK settings.ini)

Two user-home files silently override what NixOS/dconf sets — both caused the
2026-09-07 "every app icon is a placeholder" incident:

**`~/.local/share/icons/hicolor/index.theme`** — third-party installers
(WinPodX did this) rewrite the user hicolor theme index. KDE resolves the
hicolor theme from the *first* data dir providing it (XDG_DATA_HOME wins) and
honors that index's `Directories=` list — a rewrite listing only
`scalable/apps` makes every hicolor-served app icon a placeholder in the
taskbar/start menu, while desktop icons (`breeze`, `Mint-*`) keep working.
Restore the canonical index and re-login:

```bash
cp "$(nix eval --raw nixpkgs#hicolor-icon-theme)/share/icons/hicolor/index.theme" \
  ~/.local/share/icons/hicolor/index.theme
```

**`~/.config/gtk-{3.0,4.0}/settings.ini` + `~/.gtkrc-2.0`** — written by KDE
System Settings (GNOME/GTK Appearance) and Cinnamon's theme tool; these
*outrank dconf* for GTK apps (`gtk-icon-theme-name`, cursor, font). A stale
pin (`oxygen`, `breeze`, …) beats whatever the Appearance dialog shows — fix
the ini, not dconf.

Store-side caches are fine: the system-path build runs `gtk-update-icon-cache`
over merged theme dirs (watch the switch log). Stale-cache risks live in the
user dir: `~/.local/share/icons/hicolor/icon-theme.cache` and
`~/.cache/ksycoca6_*` — both safe to delete, both auto-regenerate.

## TUvpn (TU Wien VPN)

`tuvpn` (defined in `modules/study.nix`) wraps openconnect with the flags from
TU Wien's [OpenConnect KB page](https://colab.tuwien.ac.at/spaces/SVCSP/pages/141888142/OpenConnect).
NetworkManager's VPN UI (nm-applet) can't do TUvpn: the 2FA flow needs `--no-external-auth`,
which NetworkManager doesn't pass.

```bash
tuvpn          # sudo password → network password → 6-digit MFA code; Ctrl+C to disconnect
tuvpn -b       # same, but runs in the background; stop it with: sudo pkill -SIGINT openconnect
TUVPN_PROFILE=2_Alles_getunnelt tuvpn   # route all traffic through TU instead of just TU traffic
```

- **Username:** read from `~/.config/tuvpn/user` (one line,
  `<UserID>@student.tuwien.ac.at`) if it exists, otherwise openconnect asks.
  It lives outside the repo on purpose — this repo is public.
- **Profiles:** `1_TU_getunnelt` (default, only TU traffic),
  `2_Alles_getunnelt` (everything), `3_TU_ohne_fixe_Adresse` (pool IP instead
  of the fixed one).
- **Codes rejected?** TOTP needs a roughly correct clock on the phone and the
  laptop — check `timedatectl`.
- **Stopped working?** Compare the wrapper against the KB page first; Campus
  IT documents OpenConnect but doesn't guarantee it long-term.

## Known upstream issues

### Steam dropdown menus close instantly under Niri

xwayland-satellite 0.8.2's popup handling regressed: Steam menus (Friends,
right-click, top bar) close within ~0.3s under Niri. Worked around by a
**confirmed pin to satellite 0.8.1** in `modules/desktop/niri/_core.nix`
(verified 2026-09-03). Games are unaffected; the Steam client works fully in
the x11 boot (XFCE, qtile).

Removal procedure: when nixpkgs ships a fixed satellite release, revert the
pin to plain `pkgs.xwayland-satellite`, switch, and test Steam dropdowns in a
Niri session before deleting the pin comment. Track:
- https://github.com/Supreeeme/xwayland-satellite/issues/468
- the satellite rewrite (issue #373) — the real fix

### helium-update: to iron out (notices a release only once the Linux build exists)

Helium publishes in two repos. The browser is tagged in `imputnet/helium`
(`0.21.3`); `imputnet/helium-linux` builds it and tags `0.21.3.1` about an
hour later (0.21.1: 77 min, 0.21.2: 59 min, 0.21.3: 72 min after the browser
tag). `helium-update` (`pkgs/helium/update.nix`) and the launch-time notifier
(`checkUpdate` in `pkgs/helium/package.nix`) read only `helium-linux`'s
`releases/latest` redirect, so until the Linux release exists there is nothing
to download and nothing to notify about.

Seen 2026-11-13: browser on 0.21.2.1, `0.21.3` visible on GitHub for an hour,
no notification until `0.21.3.1` appeared. The version comparison itself is
fine; the experience wants ironing out:

- The notifier runs only when the browser launches, so it stays quiet while the
  browser is left open for days.
- No heads-up that a release is coming. Options: also watch `imputnet/helium`
  and say "0.21.3 is out, Linux build pending" without offering `helium-update`,
  or just accept the ~1 h lag and document it.
- `releases/latest` skips pre-releases and drafts, and every launch notifies
  again (no throttling). Decide if either matters.

Re-check with the next release: compare the `helium` tag time with the
`helium-linux` one, and with when the notification actually appeared.

### Obsidian: blank window on electron 43.8.3

After the 2026-10-23 nixpkgs bump, Obsidian opened as an empty window:
electron 43.8.3 throws in its own `renderer_init` (`web-frame.ts`,
`Cannot read properties of undefined (reading 'defineProperty')`) before
Obsidian's code runs. Same on Wayland and X11; electron 43.7.11 and 42.11.18
run the same `app.asar` fine. Worked around by
`obsidian.override { electron = electron_42; }` in `modules/study.nix`.

Removal: after a nixpkgs bump, test the new electron without switching:

```bash
"$(nix build --no-link --print-out-paths .#nixosConfigurations.spectre.pkgs.electron)/bin/electron" \
  "$(nix build --no-link --print-out-paths .#nixosConfigurations.spectre.pkgs.obsidian)/share/obsidian/app.asar"
```

If the vault renders, drop the override.

## Finding things in nixpkgs

```bash
nix search nixpkgs <name>          # search packages
nix eval nixpkgs#floorp-bin.version # check a package's version in your pinned nixpkgs
```
