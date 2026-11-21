#!/usr/bin/env bash
# Runs ./custard against a throwaway repo and $HOME. Usage: tests/custard.test.sh
set -uo pipefail
SRC=$(cd "$(dirname "$0")/.." && pwd)/custard
fail=0
expect() { if [[ $2 == "$3" ]]; then echo "ok   $1"; else echo "FAIL $1: expected [$2] got [$3]"; fail=1; fi; }
g() { git -C "$R" -c user.name=t -c user.email=t@t "$@"; }
C() { "$R/custard" "$@"; }
setup() {
  T=$(mktemp -d); export HOME=$T/home XDG_STATE_HOME=$T/state; mkdir -p "$HOME"
  R=$T/repo; mkdir -p "$R/dots/.config/app" "$R/dots/.config/hypr/custom"
  cp "$SRC" "$R/custard"
  for f in a b c; do echo v1 > "$R/dots/.config/app/$f.conf"; done
  echo seed > "$R/dots/.config/hypr/hypridle.conf"
  echo seed > "$R/dots/.config/hypr/custom/env.lua"
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t  # git am needs an identity
  g init -q && g add -A && g commit -qm init
}

# --- check ---
setup
C check >/dev/null; expect "check: clean repo passes" 0 $?
echo "path=/home/${USER:-$(id -un)}/x" > "$R/dots/.config/app/leak.conf"; g add -A
C check --staged >/dev/null 2>&1; expect "check: staged own home path blocks" 1 $?
echo "path=$HOME/x" > "$R/dots/.config/app/leak.conf"; g add -A
C check --staged >/dev/null 2>&1; expect "check: staged \$HOME path blocks" 1 $?
echo 'e.g., /home/user/Pictures' > "$R/dots/.config/app/leak.conf"; g add -A
C check --staged >/dev/null 2>&1; expect "check: generic example path passes" 0 $?
echo 'api_key = "abcdefghijklmnop1234"' > "$R/dots/.config/app/leak.conf"; g add -A
C check --staged >/dev/null 2>&1; expect "check: staged key blocks" 1 $?
echo '~/.config/x' > "$R/dots/.config/app/leak.conf"; g add -A
C check --staged >/dev/null; expect "check: tilde path passes" 0 $?

# --- deploy / status / pull / push ---
setup
C deploy; expect "deploy: copies file" v1 "$(cat "$HOME/.config/app/a.conf")"
expect "deploy: records sha" "$(g rev-parse HEAD)" "$(cat "$XDG_STATE_HOME/custard/deployed")"
expect "status: clean after deploy" "" "$(C status)"

echo local > "$HOME/.config/hypr/hypridle.conf"
echo v2 > "$R/dots/.config/hypr/hypridle.conf"; g commit -qam seed2
C deploy; expect "deploy: seed not overwritten" local "$(cat "$HOME/.config/hypr/hypridle.conf")"

echo v2 > "$R/dots/.config/app/a.conf"; g commit -qam repo-a      # repo-only change
C deploy .config/app/b.conf                                          # partial deploy keeps old sha
echo live > "$HOME/.config/app/b.conf"                              # live-only change
echo r2 > "$R/dots/.config/app/c.conf"; g commit -qam repo-c        # both
echo l2 > "$HOME/.config/app/c.conf"
expect "status: buckets" $'repo-changed  .config/app/a.conf\nlive-changed  .config/app/b.conf\nboth          .config/app/c.conf' "$(C status)"

echo dirty >> "$R/dots/.config/app/a.conf"
C deploy 2>/dev/null; expect "deploy: refuses dirty tree" 1 $?
g checkout -q -- dots

C pull ~/.config/app/b.conf; expect "pull: live -> repo" live "$(cat "$R/dots/.config/app/b.conf")"
C push .config/app/c.conf;   expect "push: repo -> live" r2 "$(cat "$HOME/.config/app/c.conf")"
rm "$HOME/.config/app/a.conf"
expect "status: missing" "missing       .config/app/a.conf" "$(C status .config/app/a.conf)"

exit $fail
