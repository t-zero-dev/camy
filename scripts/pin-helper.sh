#!/usr/bin/env bash
# After a public helper-* GitHub Release exists, download both assets, verify
# they are ELF executables matching SHA256SUMS, and write helper/release.pin.
# Does not commit.
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."

die() { printf '%s\n' "$@" >&2; exit 1; }
tag=${1:-}
[[ $tag =~ ^helper-[A-Za-z0-9._-]+$ ]] || die "Usage: bash scripts/pin-helper.sh helper-<version>"

repo=t-zero-dev/camy
MAX_HELPER_BYTES=4194304
install -d -m 700 -- "${XDG_CACHE_HOME:-$HOME/.cache}/camy"
work=$(mktemp -d "${XDG_CACHE_HOME:-$HOME/.cache}/camy/pin.XXXXXX")
trap 'rm -rf "$work"' EXIT

fetch_capped() {
  local url=$1 dest=$2 cap=$3 curl_rc
  set +e
  curl -fsSL --proto https --proto-redir https \
    --connect-timeout 10 --max-time 30 --retry 2 --retry-max-time 30 \
    --max-filesize "$cap" \
    -A "camy/$tag (https://github.com/t-zero-dev/camy)" -- "$url" \
    | head -c "$cap" > "$dest"
  curl_rc=${PIPESTATUS[0]}
  set -e
  [[ -s $dest ]] || die "Could not download $url. Publish GitHub Release $tag first."
  local sz
  sz=$(stat -c %s -- "$dest")
  [[ $sz -gt 0 && $sz -lt $cap ]] || die "$url exceeds $cap byte cap or is empty"
  if [[ $curl_rc -ne 0 && $curl_rc -ne 23 && $curl_rc -ne 141 ]]; then
    die "Could not download $url (curl exit $curl_rc)."
  fi
}

sums=$work/SHA256SUMS
fetch_capped "https://github.com/$repo/releases/download/$tag/SHA256SUMS" "$sums" 65536

pin=$work/release.pin
{
  printf '# Verified public helper release; update through scripts/release.sh helper pin.\n'
  printf 'tag=%s\n' "$tag"
  printf 'repo=%s\n' "$repo"
} > "$pin"

for arch in x86_64 aarch64; do
  asset=camy-helper-$arch-unknown-linux-gnu
  url=https://github.com/$repo/releases/download/$tag/$asset
  dest=$work/$asset
  fetch_capped "$url" "$dest" "$MAX_HELPER_BYTES"
  [[ $(head -c 4 "$dest") == $'\x7fELF' ]] || die "$asset is not an ELF executable"
  sum=$(sha256sum -- "$dest" | awk '{print $1}')
  expected=$(awk -v a="$asset" '$2 == a {print $1; exit}' "$sums")
  [[ $expected =~ ^[a-f0-9]{64}$ ]] || die "SHA256SUMS missing entry for $asset"
  [[ $sum == "$expected" ]] || die "SHA256SUMS mismatch for $asset ($sum != $expected)"
  printf 'asset_%s=%s\n' "$arch" "$asset" >> "$pin"
  printf 'sha256_%s=%s\n' "$arch" "$sum" >> "$pin"
done

# shellcheck source=helper-pin.sh
source scripts/helper-pin.sh
read_helper_pin "$pin"
install -m 644 "$pin" helper/release.pin
printf 'Wrote helper/release.pin for %s (not committed).\n' "$tag"
