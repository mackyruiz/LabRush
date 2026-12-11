#!/usr/bin/env bash
# Fetch the Kenney Furniture Kit (CC0) GLB models used by LabRush FP.
# Idempotent: downloads into .cache/kenney and copies the selected files only.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CACHE="$ROOT/.cache/kenney"
OUT="$ROOT/assets/kenney/furniture"
UA="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
SOURCE_NOTE="$CACHE/source.txt"

PACK="furniture-kit"

MODELS=(
  kitchenCabinet
  kitchenCabinetDrawer
  kitchenSink
  kitchenFridgeLarge
  trashcan
  desk
  sideTableDrawers
  computerScreen
  computerKeyboard
  computerMouse
  chairDesk
  doorway
  lampSquareCeiling
  pottedPlant
  bookcaseClosed
  coatRackStanding
  cardboardBoxClosed
  books
)

mkdir -p "$CACHE" "$OUT"

die() {
  printf 'fetch-furniture: %s\n' "$1" >&2
  printf 'fetch-furniture: if kenney.nl changed its download endpoint, download the pack manually,\n' >&2
  printf 'fetch-furniture: extract it to .cache/kenney/furniture-kit/ and re-run this script.\n' >&2
  exit 1
}

# ---- download ------------------------------------------------------------
DEST="$CACHE/$PACK"
if [ ! -f "$CACHE/$PACK/.complete" ]; then
  HEX="$(printf 'assets/%s' "$PACK" | xxd -p | tr -d '\n')"
  printf 'fetch-furniture: requesting %s\n' "$PACK"
  JSON="$(curl -fsS -m 60 \
    -H "User-Agent: $UA" \
    -H "Referer: https://kenney.nl/assets/$PACK" \
    -H "Origin: https://kenney.nl" \
    "https://kenney.nl/download-link/$HEX" 2>/dev/null)" \
    || die "kenney.nl returned an error for $PACK"
  URL="$(printf '%s' "$JSON" | python3 -c 'import json,sys; print(json.load(sys.stdin)["url"])' 2>/dev/null)" \
    || die "could not parse the signed URL JSON for $PACK"
  curl -fL -m 300 -H "User-Agent: $UA" -o "$CACHE/$PACK.zip" "$URL" \
    || die "download failed for $PACK"
  printf 'kenney:https://kenney.nl/assets/%s\n' "$PACK" >> "$SOURCE_NOTE"
  mkdir -p "$DEST"
  unzip -qo "$CACHE/$PACK.zip" -d "$DEST" || die "unzip failed for $PACK"
  touch "$CACHE/$PACK/.complete"
fi

# ---- copy selected models -------------------------------------------------
for name in "${MODELS[@]}"; do
  dest="$OUT/$name.glb"
  if [ -f "$dest" ]; then
    continue
  fi
  src="$(find "$DEST" -type f -ipath "*Models/GLTF format/$name.glb" | sort | head -n 1)"
  if [ -z "$src" ]; then
    src="$(find "$DEST" -type f -iname "$name.glb" | sort | head -n 1)"
  fi
  [ -n "$src" ] || die "missing $name.glb in $PACK (asset layout changed)"
  cp "$src" "$dest"
  printf 'fetch-furniture: %s -> %s\n' "${src#"$CACHE/"}" "${dest#"$ROOT/"}"
done

lic="$(find "$DEST" -type f -iname 'License.txt' | sort | head -n 1)"
[ -n "$lic" ] || die "missing License.txt in $PACK"
cp "$lic" "$OUT/License-furniture-kit.txt"

printf 'fetch-furniture: done\n'