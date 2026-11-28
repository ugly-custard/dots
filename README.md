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
- deploys.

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

## Credits

The shell started as a copy of [end4-pC](https://github.com/pctrade/end4-pC) (pctrade),
itself built on [illogical-impulse](https://github.com/end-4/dots-hyprland) (end-4).
Tailscale, OCI VPS, cheatsheet and the tab-strip sidebar come from
[immaterial-impulse](https://github.com/XephyLon/immaterial-impulse) (XephyLon).
GPL-3.0; third-party licenses in `licenses/`.
