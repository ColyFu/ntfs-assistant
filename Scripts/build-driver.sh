#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="/opt/homebrew/opt/libtool/libexec/gnubin:/opt/homebrew/bin:$PATH"
export PKG_CONFIG_PATH="/usr/local/lib/pkgconfig"
export MACOSX_DEPLOYMENT_TARGET=26.0
pkg-config --exists 'fuse >= 2.6.0'
mkdir -p .build/driver
cd .build
archive=ntfs-3g-2026.9.28.tar.gz
if [[ ! -f $archive ]]; then
    curl --proto '=https' --proto-redir '=https' --fail -L --retry 2 -o "$archive" https://github.com/tuxera/ntfs-3g/archive/refs/tags/2026.9.28.tar.gz
fi
echo "8a75293f07bf40df5701d296de32a4cb0e46d6ae135abb4f41b438df9868a390  $archive" | shasum -a 256 -c -
src=$(mktemp -d "$PWD"/ntfs-src.XXXXXX)
tar -xzf "$archive" --strip-components=1 -C "$src"
out=$PWD/driver
cd "$src"
export CFLAGS="-O2 -arch arm64 -ffile-prefix-map=$PWD=/src"
./autogen.sh
./configure --prefix=/usr --with-fuse=external --disable-plugins --disable-crypto --disable-ntfsprogs --disable-shared --enable-static
make -j4
cp src/ntfs-3g src/ntfs-3g.probe COPYING COPYING.LIB AUTHORS "$out/"
cd "$out"
install_name_tool -change /usr/local/lib/libfuse.2.dylib '@loader_path/libfuse.2.dylib' ntfs-3g
for file in ntfs-3g ntfs-3g.probe; do
    /usr/bin/strip -x "$file"
    /usr/bin/codesign -f -s - "$file"
    otool -L "$file"
    ! otool -L "$file" | grep -E '(/opt/|/usr/local/|/Users/)' || exit 1
done
