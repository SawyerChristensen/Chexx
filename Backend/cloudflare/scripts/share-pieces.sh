#!/bin/sh
# Writes the pictures the Worker `hexchess-share` carries inside it, in base64:
#
#   src/share/pieces.ts   the twelve pieces at the size the board's picture draws them
#                         (src/share/picture.ts), from the app's own
#                         (HexChessKit/UI/Resources/Pieces.xcassets)
#   src/share/icon.ts     a link's icon: the app's icon, flat and square, from
#                         ~/HexChessCollection/flatIcon512.png, or the file named as the first
#                         argument. Left as it is where that file is not found.
#
# Run again after the pieces' art, the picture's size or the icon changes, and commit what changed.
# Needs a Mac: `sips` does the resizing.
set -eu
cd "$(dirname "$0")/.."
pieces=$(cd ../.. && pwd)/HexChessKit/UI/Resources/Pieces.xcassets
size=85   # a tile's radius, 50, times the app's `BoardTheme.pieceScale`, 1.7
small=$(mktemp -d)/piece.png
{
  echo "// Written by scripts/share-pieces.sh from the app's pieces: do not edit by hand. Each is a PNG"
  echo "// of $size pixels a side, in base64, by the name its image has in the app."
  echo
  echo "export const pieceSize = $size;"
  echo
  echo "export const piecePNGs: Record<string, string> = {"
  for side in white black; do
    for kind in pawn knight bishop rook queen king; do
      sips -s format png -z $size $size "$pieces/${side}_${kind}.imageset/${side}_${kind}.png" --out "$small" > /dev/null
      echo "  ${side}_${kind}: \"$(base64 < "$small" | tr -d '\n')\","
    done
  done
  echo "};"
} > src/share/pieces.ts
wc -c src/share/pieces.ts

flat=${1:-$HOME/HexChessCollection/flatIcon512.png}
edge=192   # what a phone asks of an apple-touch-icon and a browser's tab makes smaller
if [ -f "$flat" ]; then
  sips -s format png -z $edge $edge "$flat" --out "$small" > /dev/null
  {
    echo "// Written by scripts/share-pieces.sh from the app's flat icon (flatIcon512.png, in Sawyer's"
    echo "// HexChessCollection): do not edit by hand. A PNG of $edge pixels a side, in base64."
    echo
    echo "export const iconSize = $edge;"
    echo
    echo "export const iconPNG = \"$(base64 < "$small" | tr -d '\n')\";"
  } > src/share/icon.ts
  wc -c src/share/icon.ts
else
  echo "No flat icon at $flat: src/share/icon.ts is left as it is." >&2
fi
