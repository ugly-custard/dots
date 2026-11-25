#!/usr/bin/env bash
# Plymouth boot splash (Arch + mkinitcpio). The kernel command line is left to
# the user: a wrong cmdline is an unbootable machine.
set -euo pipefail

src=$(dirname "$0")/custard
dest=/usr/share/plymouth/themes/custard
mk=/etc/mkinitcpio.conf
[[ -f $mk ]] || { echo "plymouth: $mk missing, only mkinitcpio is supported" >&2; exit 1; }

sudo pacman -S --needed --noconfirm plymouth

# The theme and hook live in the initramfs, so any change to either needs a
# rebuild, and a rerun with nothing changed should not pay for one.
rebuild=0
if ! diff -rq "$src" "$dest" >/dev/null 2>&1; then
  sudo mkdir -p "$dest"
  sudo cp -f "$src"/* "$dest/"
  rebuild=1
fi

if ! grep -Eq '^HOOKS=.*[( ]plymouth[ )]' "$mk"; then
  sudo cp "$mk" "$mk.pre-custard-plymouth"
  # Right after udev (busybox) or systemd (systemd-based initramfs), else base.
  for after in udev systemd base; do
    grep -Eq "^HOOKS=.*[( ]${after}[ )]" "$mk" || continue
    sudo sed -i -E "s/^(HOOKS=.*[( ])${after}([ )])/\1${after} plymouth\2/" "$mk"
    break
  done
  grep -Eq '^HOOKS=.*[( ]plymouth[ )]' "$mk" || {
    sudo mv "$mk.pre-custard-plymouth" "$mk"
    echo "plymouth: could not add the hook to $mk, add it by hand" >&2
    exit 1
  }
  echo "plymouth: hook added to $mk (backup: $mk.pre-custard-plymouth)"
  rebuild=1
fi

if ((rebuild)) || [[ $(plymouth-set-default-theme) != custard ]]; then
  sudo plymouth-set-default-theme -R custard
fi

grep -qw splash /proc/cmdline || {
  echo "plymouth: add 'quiet splash' to the kernel command line, then reboot."
  if [[ -f /etc/default/grub ]]; then
    echo "  e.g. GRUB_CMDLINE_LINUX_DEFAULT=\"loglevel=3 quiet splash\" in /etc/default/grub, then: sudo grub-mkconfig -o /boot/grub/grub.cfg"
  fi
}
