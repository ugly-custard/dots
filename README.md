# custard

Personal Hyprland + Quickshell dotfiles. Arch Linux only.

My nvim configuration can be found at [ugly-custard/nvim](https://github.com/ugly-custard/nvim) and my wallpapers at [ugly-custard/walls](https://github.com/ugly-custard/walls).
The previous dotfiles live on the [`old`](https://github.com/ugly-custard/dots/tree/old) branch.

```bash
git clone https://github.com/ugly-custard/dots ~/repos/dots/custard
cd ~/repos/dots/custard && ./custard install
```

Run `custard help` for the commands and `custard help <command>` for one of them. `custard status` and `custard diff` show what differs between the repo and `$HOME`; `custard deploy -n` shows what a deploy would do.

Zsh completion is deployed to `~/.config/zsh/completions/_custard`. Add `fpath+=(~/.config/zsh/completions)` before `compinit` in your `.zshrc`.

## What's different

The shell is based on [end4-pC](https://github.com/pctrade/end4-pC) (pC), a fork of [illogical-impulse](https://github.com/end-4/dots-hyprland) (ii). Some features come from [immaterial-impulse](https://github.com/XephyLon/immaterial-impulse) (ImI), another ii fork.

### New here

In none of the three:

- **Keycast**: shows the keys you press on screen, for screencasts.
- **Tailnet tab**: devices with ping, copy IP, SSH and send file, an exit-node picker, and a Taildrop inbox.
- **OCI VPS tab**: every Oracle Cloud account in `~/.oci/config`, with Always Free usage, live stats and start/stop/reboot.
- **AI usage from [omp](https://github.com/can1357/oh-my-pi)**: the providers' own limits for every logged-in account, with reset countdowns. pC reads Claude Code and Codex session logs instead.
- **Automatic game mode** while a detected game is focused (off by default).
- **Quickshell rebuild button**, for when a Qt update breaks the prebuilt package.
- **`custard` command**: installs, deploys without losing live edits, and ports single upstream commits.

### Added from ImI

- Phone tab: notifications, contacts, app mirroring, webcam and microphone. QR-code pairing and working without KDE Connect were added here.
- Typing test in the cheatsheet.
- Screen recording with instant replay, and a result panel after screenshots.
- OLED screensaver (off by default).
- Reboot into a chosen firmware boot entry from the session screen.
- On-screen keyboard lights up the physical keys you press.
- OSD for caps lock, num lock, keyboard layout and audio device changes.
- Drop shelf opens at the cursor (`Super+U`).
- Bar popups share one sliding card; the dock hides only when a window covers it.
- Animation speed and reduce-motion settings.

### Restored from ii

- Cheatsheet with keybinds and the periodic table, using ImI's version.
- Tab-strip left sidebar, as an option next to pC's home page (the default).

### Changed from pC

- One VPN tile and dialog for NetworkManager profiles, Proton VPN, Cloudflare WARP and Tailscale exit nodes.
- GPU, GPU temperature and VRAM in the bar's resources.
- Settings pages load in the background instead of blocking the shell.
- Background processes stop with the shell, and unused features don't poll.
- The in-shell updater pulls and deploys this repo.

### Already in pC, not in ii

Dynamic island, extra desktop widgets, live wallpapers, wallpaper collages, Wallhaven search, lyrics, equalizer, football scores, web apps, shareable presets, screen frame, glass effects, Niri support, and the dashboard-style settings with monitor and icon-theme configuration.

### Outside the shell

Configs ii doesn't ship: zsh (replacing fish), tmux, lf, kanata, zathura, git, paru, fastfetch and limusic. Matugen also themes btop, cava, kitty, tmux, limusic and SDDM. ii's Waffle panels, foot and starship aren't included.

## Install

`./custard install` is safe to rerun. It:

- asks to set transparent huge pages to `madvise`;
- builds `pkg/microtex` (the AI chat's LaTeX renderer; skipped once installed) and installs the `pkg/custard-*` meta-packages with paru, bootstrapping paru first if needed;
- creates the Python venv in `~/.local/state/custard/.venv`;
- adds you to `video` and `input`;
- sets up v4l2loopback for the phone webcam;
- opens the KDE Connect ports if firewalld or ufw is running;
- enables ydotool;
- links `~/.local/bin/custard` to the repo's script;
- deploys;
- lists the optional packages and which are missing.

Flags:

- `--qs-only`: run `custard qs` instead of the full deploy, so only the Quickshell config is synced.
- `--sddm`: install the SDDM login theme ([imi-sddm-theme](https://github.com/XephyLon/imi-sddm-theme)), which follows the wallpaper.
- `--plymouth`: install the boot splash. You add `quiet splash` to the kernel command line yourself.

When `deploy` or `qs` finds a file you edited live, it asks whether to keep or overwrite it. Without a terminal, it keeps the file.

`--force` overwrites without asking. Either way, every overwritten file is first backed up to `~/.local/state/custard/backup/<time>/`.

To undo the THP setting:

```bash
sudo rm /etc/tmpfiles.d/custard-thp.conf
echo always | sudo tee /sys/kernel/mm/transparent_hugepage/enabled
```

### Optional packages

`custard deps` lists the optional packages, whether each is installed, and what it adds. The VPN dialog hides providers that aren't installed, and Proton VPN until you sign in. After setting one up, restart the shell with `Ctrl+Super+R`.

- Proton VPN: `paru -S proton-vpn-cli`, then `protonvpn signin <username>`.
- Cloudflare WARP: `paru -S warp-cli`, then `sudo systemctl enable --now warp-svc` and `warp-cli registration new`.
- OpenVPN files: `paru -S networkmanager-openvpn` (`proton-vpn-cli` already pulls it in).

## Credits

The shell started as a copy of [end4-pC](https://github.com/pctrade/end4-pC) (pctrade),
itself built on [illogical-impulse](https://github.com/end-4/dots-hyprland) (end-4).
The typing test, phone tab, base Tailscale service and the rest of
[Added from ImI](#added-from-imi) come from
[immaterial-impulse](https://github.com/XephyLon/immaterial-impulse) (XephyLon).
GPL-3.0; third-party licenses in `licenses/`.
