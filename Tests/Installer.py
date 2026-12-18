#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Exercise Installer's own choice evaluator. Never start an installation."""
import os
import plistlib
from pathlib import Path
import subprocess
import shutil
import tempfile
import xml.etree.ElementTree as ET

root = Path(__file__).resolve().parents[1]
os.chdir(root)
stage = Path(Path(".build/latest").read_text().strip())
version = plistlib.loads(Path("Packaging/Info.plist").read_bytes())["CFBundleShortVersionString"]
product = Path("dist") / f"NTFS-Assistant-{version}-arm64.pkg"
definition = Path("Packaging/Product/Distribution.xml").read_text()
fuse = "/Library/Filesystems/macfuse.fs/Contents"
dylib = "/usr/local/lib/libfuse.2.dylib"
ext = fuse + "/Extensions/26/macfuse.kext"


def read_choices(path):
    out = subprocess.check_output(
        ["/usr/sbin/installer", "-showChoicesXML", "-pkg", str(path), "-target", "/"],
        stderr=subprocess.STDOUT,
    )
    items = plistlib.loads(out)[0]["childItems"]
    return [item["choiceIdentifier"] for item in items if item["choiceIsSelected"]]


def check(label, path, include_fuse):
    wanted = ["check"] + (["core", "pane"] if include_fuse else []) + ["assistant", "service"]
    choices = read_choices(path)
    assert choices == wanted, (label, choices, wanted)
    print("PASS", label, choices, flush=True)


def expected():
    path = Path(fuse) / "Info.plist"
    if not path.exists():
        return True
    v = tuple(map(int, plistlib.loads(path.read_bytes())["CFBundleVersion"].split(".")))
    return v <= (5, 5, 0) and (v < (5, 5, 0) or not Path(dylib).exists() or not Path(ext).exists())


check("host", product, expected())
with tempfile.TemporaryDirectory(dir=Path(".build").resolve()) as tmp:
    folder = Path(tmp)
    unpack = folder / "unpacked"
    subprocess.run(["/usr/sbin/pkgutil", "--expand-full", product, unpack], check=True)
    app = unpack / "Assistant.pkg/Payload/NTFS 助手.app"
    lib = unpack / ("Core.pkg/Payload" + dylib)
    subprocess.run(["/usr/bin/codesign", "--verify", "--deep", "--strict", app], check=True)
    requirement = 'anchor apple generic and identifier "libfuse.2" and certificate leaf[subject.OU] = "3T5GSNBU6W"'
    subprocess.run(["/usr/bin/codesign", "--verify", "--strict", "-R=" + requirement, lib], check=True)
    kext = unpack / ("Core.pkg/Payload" + ext)
    frameworks = unpack / ("Core.pkg/Payload" + fuse + "/Frameworks")
    for bundle in [kext, frameworks / "MFMount.framework"]:
        subprocess.run(["/usr/bin/codesign", "--verify", "--strict", "-R=anchor apple generic and certificate leaf[subject.OU] = \"3T5GSNBU6W\"", bundle], check=True)
    # Load both new libraries only in the extracted driver and ask for its version.
    # No system file is replaced and no volume is opened.
    driver = unpack / "Service.pkg/Payload/ntfs-3g"
    shutil.copyfile(lib, driver.parent / lib.name)
    result = subprocess.run([driver, "--version"], env=dict(os.environ, DYLD_FRAMEWORK_PATH=str(frameworks)),
                            capture_output=True, check=True)
    assert b"external FUSE" in result.stdout + result.stderr
    print("PASS NTFS-3G loads bundled libfuse and MFMount")
    assert (unpack / "Service.pkg/Scripts/includes-macfuse").is_file()
    assert (unpack / "Resources/License.rtf").read_bytes() == (stage / "upstream/Resources/License.rtf").read_bytes()
    for script in ["preinstall", "postinstall"]:
        assert (unpack / "Service.pkg/Scripts" / script).read_bytes() == (Path("Packaging/Install") / script).read_bytes()
    assert (unpack / "Check.pkg/Scripts/preinstall").read_bytes() == Path("Packaging/Product/Check/preinstall").read_bytes()
    assert ET.parse(unpack / "Assistant.pkg/PackageInfo").getroot().get("relocatable") == "false"
    subprocess.run([unpack / "Service.pkg/Payload/NTFSService", "--check"], check=True)
    for part in ["Assistant.pkg", "Service.pkg", "Check.pkg"]:
        for f in (unpack / part).rglob("*"):
            if f.is_file():
                data = f.read_bytes()
                assert b"/Users/" not in data and b"/opt/homebrew/Cellar/" not in data, f
    print("PASS app, service, macFUSE signature, license, scripts and paths")
    # Only redirect the lookup paths in disposable test copies of the Distribution.
    # All fixture products stay outside dist/ and use the original package parts.
    for label, ver, has_lib, has_ext, install in [
        ("fresh", None, False, False, True),
        ("old", "4.9.1", True, False, True),
        ("affected", "5.1.1", True, True, True),
        ("before-fix", "5.3.0", True, True, True),
        ("below-tested", "5.3.1", True, True, True),
        ("bundled", "5.5.0", True, True, False),
        ("missing-lib", "5.3.0", False, True, True),
        ("missing-ext", "5.5.0", True, False, True),
        ("newer", "5.6.0", True, True, False),
        ("never-downgrade", "5.6.0", False, True, False),
    ]:
        base = folder / label
        base.mkdir()
        if ver:
            (base / "Info.plist").write_bytes(plistlib.dumps({"CFBundleVersion": ver}))
        if has_lib:
            (base / "lib").touch()
        if has_ext:
            (base / "Extensions/26/macfuse.kext").mkdir(parents=True)
        xml = base / "Distribution.xml"
        xml.write_text(definition.replace(fuse, str(base)).replace(dylib, str(base / "lib")))
        fixture = base / "Preview.pkg"
        subprocess.run(["/usr/bin/productbuild", "--distribution", xml, "--package-path",
                        stage / "parts", "--resources", stage / "resources", fixture],
                       stdout=subprocess.DEVNULL, check=True)
        if label == "never-downgrade":
            try:
                read_choices(fixture)
            except subprocess.CalledProcessError as exc:
                assert "不会将其降级" in exc.output.decode(), exc.output
                print("PASS", label, "stopped for repair")
            else:
                raise AssertionError("A broken newer macFUSE should block the installation")
        else:
            check(label, fixture, install)
