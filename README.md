# nix-dots

NixOS flake for two machines and a WSL system. Both machines are installed with [disko](https://github.com/nix-community/disko) onto btrfs:

| Flake ref | Machine | User | Hardware / key bits |
|---|---|---|---|
| `.#manus` | desktop | `rykard` | AMD + NVIDIA (open kernel module, latest driver), latest kernel, niri (Wayland, via ly) + x11 boot (XFCE, qtile), PipeWire, chrony, 8G swapfile + zswap, **no hibernation** |
| `.#spectre` | laptop | `rykard` | Intel CPU + iGPU, niri (Wayland, via ly) + x11 boot (XFCE, qtile), PipeWire, chrony, 32G swapfile + zswap, **hibernation enabled**, automatic timezone (geoclue2) |
| `.#wsl` | WSL on manus's Windows | `rykard` | [NixOS-WSL](https://github.com/nix-community/NixOS-WSL), terminal only: C tools, Claude Code, `uni` |

Both disks are pinned by-id via `hostDisk` in `modules/hosts/*.nix` — manus:
`nvme-KINGSTON_SNVS500G_50026B72828C5281`, spectre: `nvme-SKHynix_HFS001TEJ9X115N_AYCBN03291020BS3U`.

## Repository layout

Dendritic setup: [flake-parts](https://flake.parts) + [import-tree](https://github.com/vic/import-tree)
auto-import every file under `modules/`. Each file is a flake-parts module that
declares a NixOS **aspect** under `flake.modules.nixos.<name>`; each host
composes its aspects in `modules/hosts/`. [hjem](https://hjem.feel-co.org/)
manages `rykard`'s `$HOME`.

```
flake.nix                  # inputs (nixpkgs, chaotic, disko, hjem, winpodx, nixos-wsl,
                           # flake-parts, import-tree)
                           # → mkFlake over import-tree ./modules
TIPS.md                    # tips & tricks (store forensics, overlays workflow, maintenance)
STM32.md                   # preliminary STM32 toolchain notes + draft toolchain aspect
hosts/
  manus/                   # desktop: hardware-configuration.nix (disko owns fileSystems)
  spectre/                 # laptop: same
  wsl/                     # just the platform; WSL has no hardware of its own
modules/
  aspects.nix              # declares the flake.modules.nixos namespace + `flake` module arg
  hosts.nix                # flake.nixosConfigurations — mkHost + all hosts
  hosts/manus.nix          # host aspect: composes aspects + host deltas (chaotic here)
  hosts/spectre.nix        # host aspect: hibernation, automatic-timezoned
  hosts/wsl.nix            # host aspect: NixOS-WSL, terminal tools, helix config
  base.nix                 # every host, WSL too: nix settings, overlays, locales, nh, eza as ls
  common.nix               # both machines, on top of base: bootloader, zswap, Wayland env,
                           # chrony, fstrim, user apps
  users.nix                # the rykard user + hjem $HOME management (dotfile deployment)
  disk.nix                 # shared disko layout (ESP + btrfs subvolumes), hostDisk option
  pipewire.nix             # audio, always on
  bluetooth.nix            # bluetooth (spectre only)
  gaming.nix  music.nix    # steam, launchers; bitwig (pinned) + skoll (from source), both via overlays/; reaper, musescore, mpv
  study.nix                # obsidian, typst/tectonic, zoom, anki; `tuvpn` (TUvpn CLI wrapper)
  uni.nix                  # `uni`: Claude Code with the Obsidian vault's shared memory; finds the vault in WSL too
  dev.nix  hdl.nix         # helix, zed, vscode + C toolchain, claude-code; ghdl, gtkwave, vhdl_ls
  embedded.nix             # STM32F334 headers + clangd config for helix (editor only, see STM32.md)
  winpodx.nix              # Windows apps as native windows (rootless Podman)
  hardware/nvidia.nix      # desktop GPU aspect
  hardware/intel.nix       # laptop iGPU aspect
  hardware/laptop.nix      # laptop power (spectre): auto-cpufreq + thermald,
                           # `power-mode`, `battery-cap`, `refresh-rate`
  xremap.nix               # Colemak-DH remapping (system daemon + per-session bridge)
  desktop.nix              # ly display manager + Oxygen cursor/icons (both hosts)
  desktop/session.nix      # tiling-session stack (niri; qtile shares the apps):
                           # waybar, rofi, quickshell, swaylock/swayidle, utils, nm-applet,
                           # sunsetr; default apps (kitty, Thunar, zathura, imv);
                           # matugen wallpaper theming (`wallpaper`, `wallpaper-pick`);
                           # GNOME Calendar + EDS/Online Accounts (Google), pavucontrol
                           # (installed only — niri's config.kdl spawns them)
  desktop/niri/            # niri aspect: default.nix + _core.nix
  desktop/_xwayland-satellite.nix  # satellite pin, for niri and sway
  desktop/x11.nix          # xfce + qtile behind lightdm (x11 specialisation only);
                           # qtile companions: dunst, xss-lock + i3lock, greenclip,
                           # screenshot-x11, xsettingsd; niri-like input settings
  specialisations.nix      # x11 boot entry next to the Wayland default
  formatter.nix            # nix fmt wrapper (perSystem)
  checks.nix               # tests run by `nix flake check` (perSystem)
  systems.nix              # systems = [ x86_64-linux ]
overlays/                  # packages pinned ahead of nixpkgs; wired via base.nix
pkgs/                      # custom package expressions used by overlays (see TIPS.md)
dotfiles/                  # sources deployed into $HOME by hjem, each to its
                           # default ~/.config location: niri/config.kdl (upstream
                           # niri default + nix-dots edits) + default wallpaper,
                           # waybar, rofi, quickshell, swayidle, sunsetr; qtile/config.py
                           # (x11 boot entry) + dunst; kitty, zathura; per-session
                           # default apps (xdg/); matugen/templates (colour files
                           # generated next to those configs);
                           # xremap system service config (deployed to /etc by xremap.nix)
```

Disk layout (both hosts): GPT on each host's `hostDisk` (by-id) — 1G ESP at `/boot`, then btrfs with subvolumes
`@root` → `/`, `@home` → `/home`, `@nix` → `/nix`, `@log` → `/var/log`, `@swap` → `/swap` (nodatacow, holds the swapfile).
All btrfs mounts use `noatime,compress=zstd`; TRIM runs weekly via `fstrim` (no `discard` mount option).

## Daily usage

The config expects the repo to live at `/home/rykard/nix-dots` (that is what `nh` is pointed at).

```bash
nh os switch          # rebuild + switch; host is auto-detected from the hostname
nix fmt               # format all nix files
nix flake update      # bump all inputs
```

`nh` is optional; the equivalent is `sudo nixos-rebuild switch --flake .#manus` (or `.#spectre`).

## Installing NixOS with disko

> ⚠️ **WARNING**: disko's `destroy` mode **erases the entire target disk**.
> Triple-check that you are targeting the machine/disk you intend to wipe, and that any data you care about is backed up first.
>
> **Never use `destroy` or `format` on manus**: Windows is on the same disk. Step 3 has its own instructions.

### Pre-flight checklist

- [ ] `hostDisk` is pinned by-id per host in `modules/hosts/*.nix`. Sanity-check it exists on the
      target before disko: `ls /dev/disk/by-id | grep -E 'KINGSTON|SKHynix'`.
- [ ] Swap sizes: manus has 8G (fine for 16G RAM, no hibernation), spectre has 32G (required for full hibernation with 32G RAM).
- [ ] **The repo is public on GitHub** — <https://github.com/stepharmony/nix-dots> — so the installer
  clones it directly, no auth needed. If it ever goes private, set up a deploy key or token for the
  installer first.
- [ ] Working internet on the target machine (nixpkgs, chaotic and the system closure are downloaded during install).

### 1. Boot the installer

1. Download the **NixOS minimal ISO** (x86_64) from <https://nixos.org/download> and flash it to a USB stick.
2. Boot the target machine from the USB stick.
3. Get network:
   - Ethernet: usually automatic (DHCP).
   - Wi-Fi: `sudo -i`, then `wpa_cli` → `add_network` / `set_network ...` / `enable_network`, or use `nmcli` if present.
4. `sudo -i` to get a root shell.

### 2. Get this repo onto the installer

```bash
# clone the public repo:
git clone https://github.com/stepharmony/nix-dots /root/nix-dots
cd /root/nix-dots

# or from another machine on the LAN:
#   scp -r /home/rykard/nix-dots root@<installer-ip>:/root/nix-dots

# or from a USB stick:
#   mount /dev/sdX1 /mnt && cp -r /mnt/nix-dots /root/ && umount /mnt
```

The location during install does not matter; after first boot the repo must end up at
`/home/rykard/nix-dots` (see post-install).

### 3. Partition, format and mount with disko

**spectre (laptop)**, wipes the whole disk:

```bash
sudo nix --extra-experimental-features 'nix-command flakes' run github:nix-community/disko -- --mode destroy,format,mount --flake .#spectre
```

What this does: reads the host's disko layout from the flake, wipes the host's `hostDisk` (by-id), creates the GPT
layout (ESP + btrfs subvolumes), formats it, and mounts everything under `/mnt`.

**manus (desktop)** shares its disk with Windows, so reuse its two Linux partitions. This erases NixOS
**including `/home`**; Windows and the ESP (which also holds Windows' boot files) stay:

```bash
root=/dev/disk/by-partlabel/disk-main-root
lsblk -o NAME,SIZE,FSTYPE,PARTLABEL "$(readlink -f $root)"   # must be the btrfs one, not Windows' ntfs
sudo mkfs.btrfs -f $root
sudo mount $root /mnt
sudo btrfs subvolume create /mnt/@root /mnt/@home /mnt/@nix /mnt/@log /mnt/@swap
sudo umount /mnt
# only mounts, never formats:
sudo nix --extra-experimental-features 'nix-command flakes' run github:nix-community/disko -- --mode mount --flake .#manus
```

If those partitions are gone (new disk), don't run disko's `destroy` until Windows is backed up.

Verify afterwards:

```bash
findmnt -t btrfs   # should show @root on /mnt plus @home, @nix, @log, @swap
findmnt /boot      # should show the vfat ESP
```

**Create the swapfile now (fast path).** The first boot would otherwise run
the swapfile-creation job inline — a one-time, *slow* affair (allocation +
`mkswap`; on spectre's DRAM-less SK hynix it crawled at ~70MB/s, 7m46s for
32G, and the job sits in `swap.target`, blocking the display manager).
`fallocate` allocates real extents (no holes → `swapon`-legal) in seconds:

```bash
# manus (8G):
sudo fallocate -l 8G /mnt/swap/swapfile
# spectre (32G):
sudo fallocate -l 32G /mnt/swap/swapfile
sudo chmod 600 /mnt/swap/swapfile
sudo mkswap /mnt/swap/swapfile
```

At boot, the `mkswap-*` unit checks the file size against `swapDevices.size`,
sees a match, and skips — swap comes up instantly.

### 4. Install the system

```bash
sudo nixos-install --flake .#manus    # or .#spectre
```

This evaluates the full configuration, downloads/builds the closure onto `/mnt`, installs the
bootloader, and finally prompts for a **root password**.

> The `disko-install` one-liner (`run github:nix-community/disko#disko-install -- --flake .#<host>`)
> combines both steps but evaluates the disk device through disko *master*, not the flake's
> pinned input — on spectre it failed with `No device passed for disk 'main'`. If you use it
> anyway, pass the device explicitly: `--disk main <hostDisk value>`. The two-step above is the
> supported path.

### 5. Set the user password (before rebooting!)

While still in the installer — where the keyboard is plain QWERTY — set
`rykard`'s password by chrooting into the freshly installed system:

```bash
sudo nixos-enter # chroot into the system nixos-install just prepared
passwd rykard
exit
```

Why here: inside the graphical session xremap remaps to Colemak-DH, but the
console TTYs and the ly greeter stay **QWERTY** — xremap only runs inside a
logged-in session. Setting the password in the ISO means never having to type
it blind on a TTY, and the QWERTY TTYs match plain muscle memory anyway.

Then:

```bash
reboot
```

1. Remove the USB stick. Boot into NixOS (Limine boot menu — first boot
   shows the current generation; pick it and the firmware falls through to
   the Limine entry).
2. Log in directly as **rykard** with the password just set — no root login needed.
3. Forgot to set it? Boot, log in as root with the step-4 password, run
   `passwd rykard` — the console TTY is plain QWERTY (xremap only remaps
   inside the graphical session).
4. (Optional hardening, later: lock the root password with `sudo passwd -l root`
   once you are sure `rykard` + sudo work.)

### 6. Post-install checklist

**Both hosts:**

- [ ] Put the repo where `nh` expects it:
  ```bash
  # either clone fresh from GitHub:
  #   git clone https://github.com/stepharmony/nix-dots /home/rykard/nix-dots
  # or copy the installer's clone out of /root (no second download):
  #   sudo cp -r /root/nix-dots /home/rykard/nix-dots
  # then fix ownership:
  #   sudo chown -R rykard:users /home/rykard/nix-dots
  ```
- [ ] Log in as `rykard` and verify daily usage works:
  ```bash
  cd /home/rykard/nix-dots && nh os switch
  ```
- [ ] btrfs subvolumes mounted: `findmnt -t btrfs`
- [ ] zswap active: `cat /sys/module/zswap/parameters/{enabled,compressor,zpool}` → expect `Y`, `zstd`, `zsmalloc`
- [ ] Swap active: `swapon --show` (manus: 8G, spectre: 32G)
- [ ] Time sync + timezone: `timedatectl` (NTP service should show chronyd; the
      timezone is managed by automatic-timezoned, see `systemctl status automatic-timezoned`)
- [ ] Weekly TRIM timer: `systemctl status fstrim.timer`
- [ ] xremap active with the Colemak-DH layout: `systemctl status xremap` (system daemon)
      and `systemctl --user status xremap-bridge` (session bridge; TTYs and ly stay
      QWERTY by design)
- [ ] ly greeter defaults to Niri —
      niri config lives at `~/.config/niri/config.kdl` (hjem-managed store
      symlink; source in `dotfiles/niri/`). The Niri session spawns waybar,
      quickshell, swayidle, swaybg, sunsetr, nm-applet, `refresh-rate watch` and the
      cliphist watcher, all reading their default `~/.config` locations —
      nothing depends on the repo path.
- [ ] hjem deployed the session configs: `ls -l ~/.config/niri/config.kdl ~/.config/waybar`
      should show store symlinks
- [ ] `nix fmt` and `nix flake check` work from the repo

**manus (desktop) only:**

- NVIDIA driver (open kernel module, latest) should be loaded: `lsmod | grep nvidia`
- niri isn't holding ~1 GB of VRAM: `nvidia-smi` (application profile in `hardware/nvidia.nix`)

**spectre (laptop) only:**

- Test hibernation: `systemctl hibernate` → power off → press power button → session should resume.
  **Do not pin `boot.resumeDevice` at the swapfile path**: `resume=/swap/swapfile` makes the initrd
  resolve a btrfs swapfile path it cannot see yet, which stalls every boot at the display manager
  (spectre, 2026-09-07 — three hung boots; bisected with `noresume` + `systemd.mask=` unit masks).
  The systemd initrd (the only initrd in nixpkgs since 2026-10) **auto-detects** the hibernation image — the
  old-config, proven-working mode. If auto-detection ever fails, the fallback is explicit physical
  params: `btrfs inspect-internal map-swapfile -r /swap/swapfile` → `resume=<by-id-part2>
  resume_offset=<N>` (offset shifts if the swapfile is ever recreated — re-run the command).
- `hosts/spectre/hardware-configuration.nix` is a **generic placeholder**. If any hardware misbehaves
  (Wi-Fi, touchpad, sensors), run `sudo nixos-generate-config` on the laptop and merge the
  `boot.initrd.*` / `hardware.*` bits from the generated file into the placeholder — **do not** let it
  re-add `fileSystems` (disko owns those).

## Installing on WSL

NixOS-WSL can pack the `wsl` host into an install file, so it starts with this config and the
`rykard` user. On a NixOS machine:

```bash
nix build .#nixosConfigurations.wsl.config.system.build.tarballBuilder
sudo ./result/bin/nixos-wsl-tarball-builder nixos.wsl
```

Copy `nixos.wsl` to Windows, then in PowerShell (WSL 2.4.4 or newer):

```powershell
wsl --install --from-file nixos.wsl
wsl -d NixOS
```

Inside, put the repo where `nh` expects it and rebuild as usual:

```bash
git clone https://github.com/stepharmony/nix-dots ~/nix-dots
nh os switch
```

A copy of the repo from when the file was made is in `/etc/nixos`, so `sudo nixos-rebuild switch`
works without the clone. `uni` needs the Windows drive at `/mnt/c`.

## Troubleshooting

- **`experimental Nix feature 'nix-command' is disabled` on the ISO** — the commands above already
  pass `--extra-experimental-features 'nix-command flakes'`; if you type other flake commands, add
  the same flag or `export NIX_CONFIG="experimental-features = nix-command flakes"` first.
- **disko errors about an existing filesystem** — that is expected on a disk that has data on it;
  the `destroy,format,mount` mode is the one that wipes it. Make sure you really want that (never on manus).
- **Wrong/mismatched disk by-id** — check `ls /dev/disk/by-id` on the target, then set `hostDisk` in
  `modules/hosts/<host>.nix` (both hosts pin theirs explicitly) **before** running disko.
- **Chaotic Nyx download issues during install** — chaotic substituters are enabled by its module
  (imported only on manus); a flaky network during `nixos-install` is the usual culprit — just rerun.
- **`nh os switch` says the flake path is wrong** — the repo must be at `/home/rykard/nix-dots`.
