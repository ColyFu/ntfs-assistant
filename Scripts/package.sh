#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $(uname -m) == arm64 && $(sw_vers -productVersion) == 26.* ]]
export MACOSX_DEPLOYMENT_TARGET=26.0
mkdir -p .build/cache dist
[[ -f .build/driver/ntfs-3g ]] || ./Scripts/build-driver.sh
version=$(plutil -extract CFBundleShortVersionString raw -o - Packaging/Info.plist)
stage=$(mktemp -d "$PWD"/.build/package.XXXXXX)
svc=$stage/service
app="$stage/disk/NTFS 助手.app"
res=$app/Contents/Resources
mkdir -p "$svc" "$res" "$app/Contents/MacOS"
compile=(/usr/bin/swiftc -swift-version 5 -O -target arm64-apple-macosx26.0 -module-cache-path .build/cache -file-prefix-map "$PWD=." -debug-prefix-map "$PWD=.")
"${compile[@]}" Sources/Shared.swift Sources/Helper.swift -o "$svc/NTFSService"
codesign --force --sign - --identifier local.ntfs.auto.service "$svc/NTFSService"
"$svc/NTFSService" --check
cp .build/driver/{ntfs-3g,ntfs-3g.probe,AUTHORS,COPYING,COPYING.LIB} Packaging/local.ntfs.auto.plist "$svc/"
cp Packaging/Info.plist "$app/Contents/"
cp NOTICE.md LICENSE "$res/"
cp .build/driver/{AUTHORS,COPYING,COPYING.LIB} "$res/"
pkgbuild --root "$svc" --install-location /Library/PrivilegedHelperTools/local.ntfs.auto --identifier local.ntfs.auto.service --version "$version" --ownership recommended --scripts Packaging/Install "$res/NTFS 自动挂载服务.pkg"
pkgbuild --nopayload --identifier local.ntfs.auto.remove --version "$version" --scripts Packaging/Remove "$res/卸载自动挂载服务.pkg"
{
    echo 'let digests = ['
    for file in "$res"/*.pkg; do
        hash=$(shasum -a 256 "$file" | cut -d' ' -f1)
        printf '    "%s": "%s",\n' "$(basename "$file" .pkg)" "$hash"
    done
    echo ']'
} > "$stage/Digests.swift"
"${compile[@]}" Sources/Shared.swift Sources/App.swift "$stage/Digests.swift" -o "$app/Contents/MacOS/NTFSAssistant"
"${compile[@]}" Sources/Icon.swift -o "$stage/Icon"
"$stage/Icon"
iconutil -c icns .build/Drive.iconset -o "$res/Drive.icns"
codesign --force --sign - --identifier local.ntfs.assistant "$app"
codesign --verify --deep --strict "$app"
for bin in "$svc/NTFSService" "$svc/ntfs-3g" "$svc/ntfs-3g.probe" "$app/Contents/MacOS/NTFSAssistant"; do
    if LC_ALL=C grep -aEq '/Users/|/opt/homebrew/Cellar/' "$bin"; then echo "Build path in binary: $(basename "$bin")" >&2;exit 1;fi
done
ln -s /Applications "$stage/disk/Applications"
cp NOTICE.md LICENSE "$stage/disk/"
if [[ -f QUICKSTART.txt ]]; then cp QUICKSTART.txt "$stage/disk/使用说明.txt"; fi
hdiutil create -ov -format UDZO -fs HFS+ -volname "NTFS 助手 $version" -srcfolder "$stage/disk" dist/NTFS-Assistant-$version-arm64.dmg
hdiutil verify dist/NTFS-Assistant-$version-arm64.dmg
cp .build/ntfs-3g-2026.9.28.tar.gz dist/
files=(NTFS-Assistant-$version-arm64.dmg ntfs-3g-2026.9.28.tar.gz)
if [[ ${1:-} != --lite ]]; then
    ./Scripts/combine.sh "$stage" "$version"
    files+=(NTFS-Assistant-$version-arm64.pkg macFUSE-5.5.0-open-components.tar.gz)
fi
(cd dist; shasum -a 256 "${files[@]}" > SHA256SUMS)
echo "$stage" > .build/latest
