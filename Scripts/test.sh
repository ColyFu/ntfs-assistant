#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/cache
swiftc -module-cache-path .build/cache Sources/Shared.swift Sources/Helper.swift -o .build/NTFSService-test
.build/NTFSService-test --check
swiftc -module-cache-path .build/cache -D SIMULATION Sources/Shared.swift Sources/Helper.swift Tests/main.swift -o .build/simulation
.build/simulation
for f in Packaging/Install/* Packaging/Remove/* Packaging/Product/Check/*; do /bin/sh -n "$f"; done
for f in Scripts/*.sh; do /bin/bash -n "$f"; done
plutil -lint Packaging/*.plist
/usr/bin/xmllint --noout Packaging/Product/Distribution.xml
if [[ ${1:-} == --image ]]; then
    test -x .build/driver/ntfs-3g
    tmp=$(mktemp -d "$PWD"/.build/check.XXXXXX)
    swiftc -module-cache-path .build/cache Sources/Shared.swift Tests/ImageTest.swift -o "$tmp/test"
    cp .build/driver/ntfs-3g{,.probe} /usr/local/lib/libfuse.2.dylib "$tmp/"
    cd "$tmp"
    mkdir scratch
    /usr/sbin/mkfile -n 48m private-check.img
    mkntfs --quick --force --label CheckNTFS private-check.img
    ./test
    rm private-check.img
fi
