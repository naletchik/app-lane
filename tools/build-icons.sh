#!/bin/zsh
# Regenerates assets/logo.png and assets/ClaudeTunnel.icns from assets/logo.svg (developer tool, macOS 14+).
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
print "assets/ClaudeTunnel.icns and assets/logo.png updated"
