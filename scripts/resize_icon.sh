#!/bin/sh
# 由手動編輯後的 1024×1024 母版縮出 AppIcon 各尺寸。
# 用法：scripts/resize_icon.sh design/AppIcon-1024.png
set -e
src="$1"
dir="$(dirname "$0")/../Guwen/Resources/Assets.xcassets/AppIcon.appiconset"
for p in 16 32 128 256 512; do
  sips -z $p $p "$src" --out "$dir/icon_${p}x${p}.png" >/dev/null
  d=$((p * 2))
  sips -z $d $d "$src" --out "$dir/icon_${p}x${p}@2x.png" >/dev/null
done
echo "resized into $dir"
