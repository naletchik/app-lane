#!/bin/zsh
# Regenerates assets/logo.png, assets/ClaudeTunnel.icns and the menu bar status icons assets/menubar/*.png
# from assets/logo.svg (developer tool, macOS 14+).
set -e
R=${0:A:h:h}; T=$(mktemp -d); trap 'rm -rf $T' EXIT
swiftc -O -o $T/render $R/tools/render-svg.swift
mkdir $T/ClaudeTunnel.iconset
for s in 16 32 128 256 512; do
  $T/render $R/assets/logo.svg $T/ClaudeTunnel.iconset/icon_${s}x${s}.png $s
  $T/render $R/assets/logo.svg $T/ClaudeTunnel.iconset/icon_${s}x${s}@2x.png $((s*2))
done
iconutil -c icns -o $R/assets/ClaudeTunnel.icns $T/ClaudeTunnel.iconset
$T/render $R/assets/logo.svg $R/assets/logo.png 256
# Menu bar status icons: the logo's outer arch and the light at its end (no tile, inner arch or glow: they
# blur at 18 pt), cropped to the arch. Like system icons, color only when attention is needed:
#   green, off  black template images, macOS paints them to match the menu bar (off: dim arch, light out)
#   yellow, red muted amber and brick red
# state  color      arch opacity  light
tints=(
  green  '#000000'  1     on
  off    '#000000'  0.38  off
  yellow '#d9a13b'  1     on
  red    '#d9564b'  1     on
)
mkdir -p $R/assets/menubar
for st c op light in $tints; do
  sed -e '/<rect /d' -e '/stroke-opacity="0.5"/d' -e '/url(#glow)/d' -e 's/r="38"/r="64"/' \
      -e 's/viewBox="0 0 1024 1024"/viewBox="226 240 572 572"/' \
      -e "s/stroke-width=\"76\"/stroke-opacity=\"$op\" stroke-width=\"76\"/" \
      -e "s/#e07856/$c/g" -e "s/#fff4ec/$c/g" $R/assets/logo.svg > $T/$st.svg
  [[ $light == off ]] && sed -i '' '/r="64"/d' $T/$st.svg
  $T/render $T/$st.svg $R/assets/menubar/$st.png 36 18   # 18 pt, Retina
  # white copies of the template icons for the README in GitHub's dark theme (install.sh skips dark/)
  [[ $c == '#000000' ]] && { mkdir -p $R/assets/menubar/dark; sed "s/#000000/#ffffff/g" $T/$st.svg > $T/$st-dark.svg
                             $T/render $T/$st-dark.svg $R/assets/menubar/dark/$st.png 36 18; }
done
print "assets/ClaudeTunnel.icns, assets/logo.png and assets/menubar/*.png updated"
