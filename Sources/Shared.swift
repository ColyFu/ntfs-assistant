import Darwin
import Foundation
import IOKit
import CryptoKit

// TotalSize refers to the mounted filesystem. Size may still report the
// physical partition size after macFUSE loses the user-space connection.
func volumeBytes(_ info: [String: Any]) -> Int64 {
  if let total = info["TotalSize"] as? Int64 { return max(0, total) }
  return 0
}
let testedLibrarySHA256 = "6ffcc5453d9a4e8ac006af2b40d4c7aaf94637b735d581f501c0a780b89b3ad5"
func compatibleLibrary(version: String, installed: Data, bundled: Data) -> Bool {
  guard version.range(of: #"^[0-9]+\.[0-9]+(\.[0-9]+)?$"#, options: .regularExpression) != nil,
    version.compare("5.5.0", options: .numeric) != .orderedAscending,
    !installed.isEmpty, installed == bundled else { return false }
  if version == "5.5.0" {
    return SHA256.hash(data: bundled).map { String(format: "%02x", $0) }.joined() == testedLibrarySHA256
  }
  return true
}
#if !SIMULATION
func libraryReady() -> Bool {
  let mf = "/Library/Filesystems/macfuse.fs/Contents"
  guard let v = NSDictionary(contentsOfFile: mf + "/Info.plist")?["CFBundleVersion"] as? String,
        FileManager.default.fileExists(atPath: mf + "/Frameworks/MFMount.framework/Versions/A/MFMount"),
        let installed = try? Data(contentsOf: URL(fileURLWithPath: "/usr/local/lib/libfuse.2.dylib")),
        let bundled = try? Data(contentsOf: URL(fileURLWithPath: home + "/libfuse.2.dylib"))
  else { return false }
  return compatibleLibrary(version: v, installed: installed, bundled: bundled)
}
#endif

let home = "/Library/PrivilegedHelperTools/local.ntfs.auto"
let controls = home + "/controls"
let heartbeat = "/var/run/local.ntfs.auto.json"
// The installer assigns this directory to the foreground console account.
#if !SIMULATION
  func configuredOwner() -> (uid_t, gid_t)? {
    var st = stat()
    guard lstat(controls, &st) == 0, (st.st_mode & S_IFMT) == S_IFDIR,
      st.st_uid >= 501, let pw = getpwuid(st.st_uid)
    else { return nil }
    return (st.st_uid, pw.pointee.pw_gid)
  }
#endif
let diskutil = "/usr/sbin/diskutil"
let fm = FileManager.default
typealias Info = [String: Any]
struct Mount {
  let node: String, target: String, fs: String, ro: Bool
  var dev: String { String(node.dropFirst(5)) }
  var name: String { (target as NSString).lastPathComponent }
  var isDevice: Bool {
    node.range(of: #"^/dev/disk[0-9]+(s[0-9]+)?$"#, options: .regularExpression) != nil
  }
  var candidate: Bool { isDevice && fs == "ntfs" && ro && safe(target) }
  var driver: Bool { isDevice && fs == "macfuse" && safe(target) }
}
func safe(_ path: String) -> Bool {
  let s = String(path.dropFirst(9))
  return path.hasPrefix("/Volumes/") && !s.isEmpty && s != "." && s != ".." && !s.contains("/")
    && !s.contains(",") && !s.contains("\\") && s.utf8.count < 240
    && s.rangeOfCharacter(from: .controlCharacters) == nil
}
#if !SIMULATION
  func mounts() -> [Mount] {
    var p: UnsafeMutablePointer<statfs>?
    let n = getmntinfo_r_np(&p, MNT_NOWAIT)
    guard n > 0, let p = p else { return [] }
    defer { free(p) }
    func str<T>(_ value: T) -> String {
      withUnsafeBytes(of: value) { String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self) }
    }
    return (0..<Int(n)).compactMap {
      let v = p[$0]
      let fs = str(v.f_fstypename)
      if fs != "ntfs" && fs != "macfuse" { return nil }
      return Mount(
        node: str(v.f_mntfromname), target: str(v.f_mntonname), fs: fs,
        ro: (v.f_flags & UInt32(MNT_RDONLY)) != 0)
    }
  }
  func run(_ bin: String, _ args: [String], capture: Bool = false) -> (code: Int32, data: Data) {
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: bin)
    proc.arguments = args
    proc.environment = [
      "PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LANG": "C", "LC_ALL": "C",
      "HOME": getuid() == 0 ? "/var/root" : NSHomeDirectory(),
    ]
    proc.standardInput = FileHandle.nullDevice
    let pipe = Pipe()
    proc.standardOutput = capture ? pipe.fileHandleForWriting : FileHandle.nullDevice
    proc.standardError = FileHandle.nullDevice
    do { try proc.run() } catch { return (-1, Data()) }
    pipe.fileHandleForWriting.closeFile()
    let data = capture ? pipe.fileHandleForReading.readDataToEndOfFile() : Data()
    proc.waitUntilExit()
    return (proc.terminationStatus, data)
  }
  func plist(_ args: [String]) -> Info {
    let r = run(diskutil, args, capture: true)
    guard r.code == 0 else { return [:] }
    return (try? PropertyListSerialization.propertyList(from: r.data, format: nil)) as? Info ?? [:]
  }
  func external() -> Set<String> {
    Set(plist(["list", "-plist", "external", "physical"])["AllDisks"] as? [String] ?? [])
  }
  func registryID(_ dev: String) -> UInt64? {
    guard let match = IOBSDNameMatching(kIOMainPortDefault, 0, dev) else { return nil }
    let service = IOServiceGetMatchingService(kIOMainPortDefault, match)
    guard service != 0 else { return nil }
    defer { IOObjectRelease(service) }
    var id: UInt64 = 0
    guard IORegistryEntryGetRegistryEntryID(service, &id) == KERN_SUCCESS else { return nil }
    return id
  }
  func stamp(_ path: String) -> String? {
    var st = stat()
    guard lstat(path, &st) == 0 else { return nil }
    return "\(st.st_ino).\(st.st_mtimespec.tv_sec).\(st.st_mtimespec.tv_nsec)"
  }

#endif
