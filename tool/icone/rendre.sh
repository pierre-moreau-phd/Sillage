#!/bin/sh
# Rend l'icône carrée (tool/icone/sillage.svg) en PNG pour Android 7 (mipmap-*/ic_launcher.png).
# Android 8 et plus utilisent l'icône adaptative (mipmap-anydpi-v26, dessins vectoriels).
# Demande rsvg-convert (librsvg). Usage : sh tool/icone/rendre.sh, depuis la racine du dépôt.
set -eu
src=tool/icone/sillage.svg
res=android/app/src/main/res
for pair in mdpi:48 hdpi:72 xhdpi:96 xxhdpi:144 xxxhdpi:192; do
  density=${pair%%:*}
  size=${pair##*:}
  rsvg-convert -w "$size" -h "$size" "$src" -o "$res/mipmap-$density/ic_launcher.png"
done
