#!/usr/bin/env bash
# Copy plugin-owned Hyprland rules into ~/.config/hypr/camy.lua and require
# them from hyprland.lua. Idempotent. Does not rewrite the rest of the file.
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."

die() { printf '%s\n' "$@" >&2; exit 1; }

is_shared_tmp() {
  case "$1" in
    /tmp|/tmp/*|/var/tmp|/var/tmp/*|/dev/shm|/dev/shm/*) return 0 ;;
  esac
  return 1
}

check_private_dir() {
  local p=$1 uid mode
  [[ -d $p ]] || die "$p is not a directory"
  [[ ! -L $p ]] || die "$p is a symlink"
  uid=$(id -u)
  [[ $(stat -c %u -- "$p") == "$uid" ]] || die "$p is not owned by uid $uid"
  mode=$(stat -c %a -- "$p")
  [[ $((8#$mode & 8#002)) -eq 0 ]] || die "$p is world-writable (mode $mode)"
}

src=$PWD/hypr/camy.lua
[[ -f $src ]] || die "missing $src"

hypr_dir=${CAMY_HYPR_DIR:-$HOME/.config/hypr}
[[ $hypr_dir == /* ]] || die "hypr dir is not an absolute path"
is_shared_tmp "$hypr_dir" && die "hypr dir $hypr_dir is shared tmp"
resolved=$(realpath -m -- "$hypr_dir")
is_shared_tmp "$resolved" && die "hypr dir resolves to shared tmp $resolved"
[[ ! -L $hypr_dir ]] || die "hypr dir is a symlink"

install -d -m 700 -- "$hypr_dir"
resolved_dir=$(realpath -e -- "$hypr_dir")
is_shared_tmp "$resolved_dir" && die "hypr dir resolves to shared tmp $resolved_dir"
check_private_dir "$hypr_dir"

dest=$hypr_dir/camy.lua
[[ ! -L $dest ]] || die "camy.lua dest is a symlink"

tmp=''
cleanup() {
  if [[ -n $tmp ]]; then
    rm -f -- "$tmp"
  fi
}
trap cleanup EXIT

changed=0
if [[ ! -f $dest ]] || ! cmp -s -- "$src" "$dest"; then
  tmp=$(mktemp "$hypr_dir/camy.lua.new.XXXXXX")
  install -m 644 -- "$src" "$tmp"
  mv -f -- "$tmp" "$dest"
  tmp=''
  changed=1
fi

lua=$hypr_dir/hyprland.lua
marker='camy-window-rules'
block=$'-- camy-window-rules: begin\npcall(require, "hypr.camy")\n-- camy-window-rules: end\n'
if [[ -f $lua && ! -L $lua ]]; then
  uid=$(id -u)
  [[ $(stat -c %u -- "$lua") == "$uid" ]] || die "hyprland.lua is not owned by uid $uid"
  lua_mode=$(stat -c %a -- "$lua")
  [[ $((8#$lua_mode & 8#002)) -eq 0 ]] || die "hyprland.lua is world-writable (mode $lua_mode)"
  if ! grep -q "$marker" "$lua" && ! grep -q 'hypr\.camy' "$lua"; then
    printf '\n%s' "$block" >> "$lua"
    changed=1
  fi
fi

if [[ $changed == 1 && ${CAMY_SKIP_HYPR_RELOAD:-} != 1 && -x /usr/bin/hyprctl ]]; then
  /usr/bin/hyprctl reload >/dev/null
fi
printf 'Installed %s\n' "$dest"
