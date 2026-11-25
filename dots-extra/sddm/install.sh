#!/usr/bin/env bash
# SDDM login theme: ImI's fork of ii-sddm-theme, installed by the fork's own
# setup.sh at a pinned commit. The fork (not upstream 3d3f/ii-sddm-theme) takes
# unattended answers and keeps the greeter's state in a user-owned staging dir,
# so matugen's hook syncs it with no sudoers rule.
set -euo pipefail

REF=1b0ac8bb647cb9089a13746bf904296c170fb74f
conf=$HOME/.config/matugen/config.toml
shellconf=$HOME/.config/custard/config.json
link=$HOME/.config/immaterial-impulse/config.json

# Without a matugen config setup.sh can only offer modes we don't pass, and
# then it prompts in a loop that never ends without a terminal.
[[ -f $conf ]] || { echo "sddm: $conf missing; run custard deploy first" >&2; exit 1; }

# The fork reads shell settings from ImI's config path only.
if [[ ! -e $link && ! -L $link ]]; then
  mkdir -p "${link%/*}"
  ln -s ../custard/config.json "$link"
elif [[ $(readlink "$link") != ../custard/config.json ]]; then
  echo "sddm: $link is not custard's config; the greeter will follow it" >&2
fi

# ii-matugen syncs shell settings too, but is only offered once the shell has
# written its config (first login).
mode=ii-matugen
[[ -f $shellconf ]] || mode=matugen-only

setup=$(mktemp)
trap 'rm -f "$setup" "$setup.toml"' EXIT
curl -fsSL "https://raw.githubusercontent.com/XephyLon/imi-sddm-theme/$REF/setup.sh" -o "$setup"

# setup.sh rewrites our tracked matugen block with its own paths; ours already
# covers the theme, so put it back whatever happens.
cp "$conf" "$setup.toml"
rc=0
IMI_SDDM_ASSUME_YES=1 IMI_SDDM_MODE=$mode IMI_SDDM_THEME_REF=$REF bash "$setup" || rc=$?
cp "$setup.toml" "$conf"

if [[ $mode == matugen-only ]]; then
  echo "sddm: greeter follows wallpaper and colors only; rerun custard install --sddm after first login to sync shell settings too"
fi
exit "$rc"
