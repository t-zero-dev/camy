#!/usr/bin/env bash
set -euo pipefail
umask 077
cd "$(dirname "$0")"
export CAMY_ROOT="$PWD"
selected_helper=${CAMY_HELPER_BINARY:-}

die() { printf '%s\n' "$@" >&2; exit 1; }

if [[ -n $selected_helper && ! -x $selected_helper ]]; then
  die "Selected helper is not executable: $selected_helper"
fi

# Plugin bootstrap: no build and no second watch process. Default is the
# hashed dest from fetch-helper. A checkout helper is used only when
# CAMY_USE_LOCAL_HELPER=1 (docs/RELEASING.md).
print_path=0
ensure=0
case ${1:-} in
  --ensure) ensure=1 ;;
  --print-path) print_path=1; ensure=1 ;;
  "") ;;
  *) die "Usage: bash run.sh [--ensure|--print-path]" ;;
esac

install_desktop_and_window() {
  bash scripts/write-desktop-entry.sh >/dev/null || true
  bash scripts/install-window-rules.sh >/dev/null || true
}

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
  [[ $((8#$mode & 8#022)) -eq 0 ]] || die "$p is group/world-writable (mode $mode)"
}

if [[ $ensure == 1 ]]; then
  if [[ -n ${CAMY_BOOTSTRAP_LOG:-} ]]; then
    [[ $CAMY_BOOTSTRAP_LOG == /* ]] || die "bootstrap log is not an absolute path"
    is_shared_tmp "$CAMY_BOOTSTRAP_LOG" && die "bootstrap log is shared tmp"
    resolved_log=$(realpath -m -- "$CAMY_BOOTSTRAP_LOG")
    is_shared_tmp "$resolved_log" && die "bootstrap log resolves to shared tmp $resolved_log"
    log_dir=$(dirname -- "$CAMY_BOOTSTRAP_LOG")
    install -d -m 700 -- "$log_dir"
    resolved_log_dir=$(realpath -e -- "$log_dir")
    is_shared_tmp "$resolved_log_dir" && die "bootstrap log dir resolves to shared tmp $resolved_log_dir"
    check_private_dir "$log_dir"
    [[ ! -L $CAMY_BOOTSTRAP_LOG ]] || die "bootstrap log is a symlink"
    if [[ -e $CAMY_BOOTSTRAP_LOG ]]; then
      [[ -f $CAMY_BOOTSTRAP_LOG ]] || die "bootstrap log is not a regular file"
      [[ $(stat -c %u -- "$CAMY_BOOTSTRAP_LOG") == "$(id -u)" ]] || die "bootstrap log is not owned by current user"
    fi
    exec 2> "$CAMY_BOOTSTRAP_LOG"
  fi
  trap install_desktop_and_window EXIT
  if [[ ${CAMY_USE_LOCAL_HELPER:-} == 1 ]]; then
    if [[ -n $selected_helper ]]; then
      [[ $print_path == 1 ]] && printf '%s\n' "$selected_helper"
      exit 0
    fi
    if [[ -x bin/camy && ! -L bin/camy ]]; then
      [[ $print_path == 1 ]] && printf '%s\n' "$PWD/bin/camy"
      exit 0
    fi
  fi
  helper=$(bash scripts/fetch-helper.sh --print-path)
  [[ $print_path == 1 ]] && printf '%s\n' "$helper"
  exit 0
fi

die "Usage: bash run.sh [--ensure|--print-path]"
