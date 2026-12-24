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
echo 'token = get_spotify_token(force_refresh=True)' > "$R/dots/.config/app/leak.conf"; g add -A
C check --staged >/dev/null 2>&1; expect "check: identifier assigned to token passes" 0 $?
echo '~/.config/x' > "$R/dots/.config/app/leak.conf"; g add -A
C check --staged >/dev/null; expect "check: tilde path passes" 0 $?

# --- deps ---
setup
mkdir -p "$R/pkg/custard-x" "$T/bin"
cat > "$R/pkg/custard-x/PKGBUILD" <<'EOF'
pkgname=custard-x
depends=(
  # comment
  have need
)
optdepends=('opt-have: does a: b' 'opt-need: does c')
EOF
printf '%s\n' '#!/bin/bash' 'shift; r=0; for p; do case $p in *need) echo "$p"; r=127 ;; esac; done; exit $r' > "$T/bin/pacman"; chmod +x "$T/bin/pacman"
printf '%s\n' '#!/bin/bash' 'echo not-found; exit 4' > "$T/bin/systemctl"; chmod +x "$T/bin/systemctl"
out=$(PATH=$T/bin:$PATH C deps); expect "deps: missing required fails" 1 $?
expect "deps: optional listed, installed required hidden" \
  $'installed optional opt-have does a: b\nmissing optional opt-need does c\nmissing required need custard-x' "$(tr -s ' ' <<< "$out")"
sed -i 's/have need/have/' "$R/pkg/custard-x/PKGBUILD"
PATH=$T/bin:$PATH C deps >/dev/null; expect "deps: missing optional passes" 0 $?
printf '%s\n' '#!/bin/bash' 'echo disabled; exit 1' > "$T/bin/systemctl"
out=$(PATH=$T/bin:$PATH C deps); expect "deps: disabled warp-svc still passes" 0 $?
expect "deps: disabled warp-svc reported" 1 "$(grep -c '^disabled .*warp-svc' <<< "$out")"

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
expect "diff: both shows each side against the deployed version" 2 "$(C diff .config/app/c.conf | grep -c '^--- .config/app/c.conf @')"
C deploy --force -n </dev/null >/dev/null
expect "deploy -n: writes nothing, flags in any order" "v1 live l2" \
  "$(cat "$HOME/.config/app/a.conf") $(cat "$HOME/.config/app/b.conf") $(cat "$HOME/.config/app/c.conf")"

echo dirty >> "$R/dots/.config/app/a.conf"
C deploy 2>/dev/null; expect "deploy: refuses dirty tree" 1 $?
g checkout -q -- dots

C pull ~/.config/app/b.conf; expect "pull: live -> repo" live "$(cat "$R/dots/.config/app/b.conf")"
C push .config/app/c.conf;   expect "push: repo -> live" r2 "$(cat "$HOME/.config/app/c.conf")"
rm "$HOME/.config/app/a.conf"
expect "status: missing" "missing       .config/app/a.conf" "$(C status .config/app/a.conf)"

# A partial sync leaves the base behind; a live file at a later committed version isn't a user edit.
setup; C deploy
echo v2 > "$R/dots/.config/app/a.conf"; g commit -qam v2; C push .config/app/a.conf
echo v3 > "$R/dots/.config/app/a.conf"; g commit -qam v3
expect "status: committed live content is repo-changed" "repo-changed  .config/app/a.conf" "$(C status .config/app/a.conf)"

# Before the first deploy there is no base; the index is not one.
setup; mkdir -p "$HOME/.config/app"; echo mine > "$HOME/.config/app/a.conf"
expect "diff: no base before first deploy compares repo with live" 1 "$(C diff .config/app/a.conf | grep -c '^+++ ~/.config/app/a.conf (live)')"

# --- qs ---
qsetup() {
  setup; Q=$R/dots/.config/quickshell/custard L=$HOME/.config/quickshell/custard
  mkdir -p "$Q"; echo v1 > "$Q/a.qml"; echo v1 > "$Q/b.qml"; echo '*.pyc' > "$Q/.gitignore"
  g add -A; g commit -qm qs; C deploy >/dev/null
}
qsetup
echo w1 > "$Q/a.qml"; C qs </dev/null >/dev/null
echo w2 > "$Q/a.qml"; C qs </dev/null >/dev/null
expect "qs: second uncommitted edit deploys" w2 "$(cat "$L/a.qml")"
g checkout -q -- "$Q/a.qml"; C qs </dev/null >/dev/null
expect "qs: reverted uncommitted edit deploys" v1 "$(cat "$L/a.qml")"
echo w3 > "$Q/a.qml"; C qs </dev/null >/dev/null; echo mine > "$L/a.qml"; echo w4 > "$Q/a.qml"
expect "qs: live edit after a qs sync is both" "both          .config/quickshell/custard/a.qml" "$(C status "$L/a.qml")"
C qs </dev/null >/dev/null; expect "qs: live edit after a qs sync is kept" mine "$(cat "$L/a.qml")"

qsetup
rm "$Q/a.qml"; echo v2 > "$Q/b.qml"; echo n > "$Q/n.qml"; echo junk > "$Q/x.pyc"
C qs </dev/null >/dev/null 2>&1; expect "qs: file deleted in the worktree doesn't abort" 0 $?
expect "qs: syncs past it, removes it, deploys new unignored files" "v2 n gone gone" \
  "$(cat "$L/b.qml") $(cat "$L/n.qml") $(cat "$L/a.qml" 2>/dev/null || echo gone) $(cat "$L/x.pyc" 2>/dev/null || echo gone)"
expect "qs: new file isn't stale or untracked on rerun" "" "$(C qs </dev/null 2>&1)"
rm "$Q/n.qml"; C qs -n </dev/null >/dev/null
expect "qs -n: removes nothing" kept "$([[ -e $L/n.qml ]] && echo kept)"
C qs </dev/null >/dev/null
expect "qs: new file removed again from the repo goes" gone "$(cat "$L/n.qml" 2>/dev/null || echo gone)"

# --- upstream / port / bump ---
setup
U=$T/up; mkdir -p "$U/sub/gone"; echo base > "$U/sub/x.qml"; echo other > "$U/sub/y.qml"; echo w > "$U/sub/w.qml"; echo z > "$U/sub/gone/z.qml"
u() { git -C "$U" -c user.name=t -c user.email=t@t "$@"; }
u init -q; u add -A; u commit -qm base
pin=$(u rev-parse HEAD)
mkdir -p "$R/dots/shell"; cp "$U/sub/x.qml" "$U/sub/y.qml" "$U/sub/w.qml" "$R/dots/shell/"   # gone/ is not kept here
echo "up $pin $U sub/ dots/shell/" > "$R/UPSTREAM"; g add -A; g commit -qm vendor
echo changed > "$U/sub/x.qml"; u commit -qam "fix x"
echo mine > "$R/dots/shell/y.qml"; g commit -qam "local y"
echo up2 > "$U/sub/y.qml"; u commit -qam "fix y"
echo z2 > "$U/sub/gone/z.qml"; u commit -qam "only gone"
u update-ref refs/remotes/origin/HEAD HEAD
out=$(CUSTARD_NO_FETCH=1 C upstream up)
expect "upstream: clean + diverged, unmapped hidden" $'clean fix x\ndiverged fix y' "$(awk '!/^==/{print $1, $3, $4}' <<<"$out")"
C port up "$(u rev-parse HEAD~2)" >/dev/null 2>&1
expect "port: applies clean commit" changed "$(cat "$R/dots/shell/x.qml")"
C port up "$(u rev-parse HEAD)" >/dev/null 2>&1; expect "port: unmapped-only commit refused" 1 $?

u mv sub/x.qml sub/x2.qml; u rm -q sub/w.qml; mkdir -p "$U/sub/new"; echo n > "$U/sub/new/n.qml"; echo z3 > "$U/sub/gone/z.qml"
u add -A; u commit -qm shuffle
before=$(g rev-parse HEAD)
C port up "$(u rev-parse HEAD)" >/dev/null 2>&1
expect "port: rename, delete, new dir as one commit" $'A\tdots/shell/new/n.qml\nD\tdots/shell/w.qml\nR100\tdots/shell/x.qml\tdots/shell/x2.qml 1' \
  "$(g diff --name-status -M "$before" HEAD) $(g rev-list --count "$before..HEAD")"

# "." maps the upstream root onto the repo root.
U2=$T/up2; mkdir -p "$U2/top"; echo t > "$U2/top/t.qml"
u2() { git -C "$U2" -c user.name=t -c user.email=t@t "$@"; }
u2 init -q; u2 add -A; u2 commit -qm base
mkdir -p "$R/top"; cp "$U2/top/t.qml" "$R/top/"
echo "rt $(u2 rev-parse HEAD) $U2 . ." >> "$R/UPSTREAM"; g add -A; g commit -qm rt
echo t2 > "$U2/top/t.qml"; u2 commit -qam "fix t"; u2 update-ref refs/remotes/origin/HEAD HEAD
expect "upstream: . dst" "clean fix t" "$(CUSTARD_NO_FETCH=1 C upstream rt | awk '!/^==/{print $1, $3, $4}')"
C port rt "$(u2 rev-parse HEAD)" >/dev/null 2>&1; expect "port: . dst" t2 "$(cat "$R/top/t.qml")"

# A commit touching two mapping lines (ii's dots/ and dots-extra/) is one local commit.
mkdir -p "$U/extra" "$R/dots-extra/e"; echo e > "$U/extra/e.sh"; u add -A; u commit -qm extra
cp "$U/extra/e.sh" "$R/dots-extra/e/"; echo "up $pin $U extra/ dots-extra/e/" >> "$R/UPSTREAM"; g add -A; g commit -qm extra
echo n2 > "$U/sub/new/n.qml"; echo e2 > "$U/extra/e.sh"; u commit -qam "fix both"
before=$(g rev-parse HEAD)
C port up "$(u rev-parse HEAD)" >/dev/null 2>&1
expect "port: two mappings, one commit" "n2 e2 1 fix both" \
  "$(cat "$R/dots/shell/new/n.qml") $(cat "$R/dots-extra/e/e.sh") $(g rev-list --count "$before..HEAD") $(g log -1 --format=%s)"

printf '%s\n' '# name sha         src' 'up   a28f6f7     x   a/ b/' 'up   a28f6f7     x   c/ d/' 'upx  a28f6f7     x   -  -' > "$R/UPSTREAM"
C upstream bump up 21733c3c
expect "bump: named source only, columns kept" $'# name sha         src\nup   21733c3c    x   a/ b/\nup   21733c3c    x   c/ d/\nupx  a28f6f7     x   -  -' "$(cat "$R/UPSTREAM")"
C upstream bump nope abc 2>/dev/null; expect "bump: unknown name fails" 1 $?

exit $fail
