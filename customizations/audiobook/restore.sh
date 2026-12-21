#!/usr/bin/env bash
# Run on a computer with a clean 0.6.25 release directory, before copying to Kindle.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
src=${1:?Pass the clean audiobook.koplugin directory}
dest=${2:?Pass a new output directory}
[[ -f "$src/_meta.lua" && ! -e "$dest" ]] || { echo 'Check source and choose an unused destination.' >&2; exit 1; }
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp -a "$src" "$tmp/plugin"
(
  cd "$tmp/plugin"
  if [[ ! -f sanotts/snt_server && -f sanotts/snt_server.bin ]]; then
    mv sanotts/snt_server.bin sanotts/snt_server
  fi
  patch --batch --forward --fuzz=0 -p1 < "$here/heartnano-v10.patch"
  mkdir -p sanotts/voice-nano
  for name in front_q8.bin model_q8.bin; do
    file=sanotts/voice-nano/$name
    if [[ ! -f "$file" ]]; then
      curl -fsSL --retry 3 "https://raw.githubusercontent.com/stradichenko/audiobook.koplugin/v0.6.25/$file" -o "$file"
    fi
  done
  sha256sum -c "$here/required.sha256"
)
mv -T "$tmp/plugin" "$dest"
