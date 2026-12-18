#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# Build only the free, noncommercial bundle. See NOTICE.md for macFUSE terms.
set -euo pipefail
cd "$(dirname "$0")/.."
stage=$1
version=$2
parts=$stage/parts
product=Packaging/Product
output=dist/NTFS-Assistant-$version-arm64.pkg
dmg=.build/macfuse-5.5.0.dmg
mkdir -p "$parts" "$stage/mnt" "$stage/upstream" "$stage/ui" "$stage/verify" .build/vendor
fetch() {
    if [[ ! -f $2 ]]; then
        curl -q -fsSL --retry 2 --proto '=https' --proto-redir '=https' -o "$2.download" "$1"
        mv "$2.download" "$2"
    fi
}
fetch "https://github.com/macfuse/macfuse/releases/download/macfuse-5.5.0/macfuse-5.5.0.dmg" "$dmg"
echo "92c21ef2db4199bcf5bddc8e6efb57b23ecb9715f74ab38cba2c77ab226d3830  $dmg" | shasum -a 256 -c -
hdiutil attach -readonly -nobrowse -mountpoint "$stage/mnt" "$dmg" >/dev/null
trap 'hdiutil detach "$stage/mnt" >/dev/null' EXIT
cp "$stage/mnt/Install macFUSE.pkg" "$stage/vendor.pkg"
hdiutil detach "$stage/mnt" >/dev/null
trap - EXIT
echo "5acf9e30bab227707de8d15eb28472a0cc9ed45709846b3e067d283294dc7f9e  $stage/vendor.pkg" | shasum -a 256 -c -
LC_ALL=C pkgutil --check-signature "$stage/vendor.pkg" > "$stage/signature.txt"
grep -F 'Developer ID Installer: Benjamin Fleischer (3T5GSNBU6W)' "$stage/signature.txt"
# Keep every byte of both original component archives, including their scripts.
xar -xf "$stage/vendor.pkg" -C "$stage/upstream"
for pkg in Core.pkg PreferencePane.pkg; do
    (cd "$stage/upstream/$pkg" && xar --distribution --compression=none -cf "$parts/$pkg" Bom PackageInfo Payload Scripts)
done
cp -R "$product/Resources" "$stage/resources"
cp "$stage/upstream/Resources/License.rtf" "$stage/resources/"
pkgbuild --nopayload --identifier local.ntfs.assistant.check --version "$version" --scripts "$product/Check" "$parts/Check.pkg"
ditto "$stage/disk/NTFS 助手.app" "$stage/ui/NTFS 助手.app"
pkgbuild --analyze --root "$stage/ui" "$stage/components.plist"
plutil -replace 0.BundleIsRelocatable -bool false "$stage/components.plist"
plutil -replace 0.BundleOverwriteAction -string upgrade "$stage/components.plist"
pkgbuild --root "$stage/ui" --component-plist "$stage/components.plist" --install-location /Applications --identifier local.ntfs.assistant.app --version "$version" --ownership recommended "$parts/Assistant.pkg"
cp -R Packaging/Install "$stage/scripts"
touch "$stage/scripts/includes-macfuse"
pkgbuild --root "$stage/service" --install-location /Library/PrivilegedHelperTools/local.ntfs.auto --identifier local.ntfs.auto.service --version "$version" --ownership recommended --scripts "$stage/scripts" "$parts/Service.pkg"
productbuild --distribution "$product/Distribution.xml" --package-path "$parts" --resources "$stage/resources" "$output"
xar -xf "$output" -C "$stage/verify"
for pkg in Core.pkg PreferencePane.pkg; do
    diff -rq "$stage/upstream/$pkg" "$stage/verify/$pkg"
done
cmp "$stage/upstream/Resources/License.rtf" "$stage/verify/Resources/License.rtf"
# Supply the open components from the exact Git submodules of macfuse-5.5.0.
archives=()
while read -r hash file; do
    name=${file%%-*}
    rev=${file#*-}
    fetch "https://github.com/macfuse/$name/archive/${rev%.tar.gz}.tar.gz" ".build/vendor/$file"
    archives+=("$file")
done < "$product/sources.sha256"
cp "$product/sources.sha256" .build/vendor/
(cd .build/vendor && shasum -a 256 -c sources.sha256)
COPYFILE_DISABLE=1 tar -czf dist/macFUSE-5.5.0-open-components.tar.gz -C .build/vendor sources.sha256 "${archives[@]}"
