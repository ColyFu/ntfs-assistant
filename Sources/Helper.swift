import Darwin
import Foundation

#if !SIMULATION
  func makeTarget(_ path: String) -> Int32 { mkdir(path, 0o755) }
  func dropTarget(_ path: String) { _ = rmdir(path) }
  func loggedIn() -> Bool {
    var st = stat()
    return lstat("/dev/console", &st) == 0 && st.st_uid == configuredOwner()?.0
  }
#endif
func eligible(_ d: Info, _ m: Mount) -> Bool {
  m.candidate && d["DeviceNode"] as? String == m.node && d["Internal"] as? Bool == false
    && d["WritableMedia"] as? Bool == true && d["WritableVolume"] as? Bool == false
    && d["FilesystemType"] as? String == "ntfs" && d["MountPoint"] as? String == m.target
    && d["OSInternalMedia"] as? Bool != true && d["RAIDMaster"] as? Bool != true
    && d["RAIDSlice"] as? Bool != true && d["BusProtocol"] as? String != "Disk Image"
}
// A denied raw-device open can map to the same NTFS-3G code as hibernation.
#if !SIMULATION
  func denied(_ device: String) -> Bool {
    let fd = open(device, O_RDONLY | O_NONBLOCK | O_CLOEXEC)
    if fd < 0 { return errno == EACCES || errno == EPERM }
    close(fd)
    return false
  }
#endif
func take(_ m: Mount, _ id: UInt64) -> String {
  func same() -> Bool { registryID(m.dev) == id }
  func current() -> Mount? { mounts().first { $0.node == m.node } }
  func freeDevice() -> Bool {
    let d = plist(["info", "-plist", m.dev])
    return d["DeviceNode"] as? String == m.node && d["Internal"] as? Bool == false
      && d["WritableMedia"] as? Bool == true && (d["MountPoint"] as? String ?? "").isEmpty
      && current() == nil && same()
  }
  let unplugged = "设备已移除或发生变化"
  let changed = "挂载状态已变化，已停止"
  let busy = "暂时只读，请关闭正在使用硬盘的程序后重试"
  guard let (owner, group) = configuredOwner(), same(), loggedIn(),
    stamp(controls + "/pause") == nil,
    current()?.target == m.target, current()?.candidate == true,
    eligible(plist(["info", "-plist", m.dev]), m), same()
  else { return changed }
  guard libraryReady() else { return "驱动库版本不匹配，保持只读。请安装修正版完整包。" }
  if denied(m.node) { return "访问被拒，仍保持只读" }
  guard same(), run(diskutil, ["unmount", m.dev]).code == 0 else { return busy }
  var created = false
  func restore(_ reason: String) -> String {
    guard same() else { return unplugged }
    if let cur = current() { return cur.ro ? reason + "，保留只读" : changed }
    if created { dropTarget(m.target) }
    guard freeDevice() else { return reason + "，请在磁盘工具检查挂载状态" }
    let ok = run(diskutil, ["mount", "readOnly", m.dev]).code == 0 && current()?.ro == true
    return reason + (ok ? "，已恢复只读" : "，请在磁盘工具检查挂载状态")
  }
  guard freeDevice() else { return restore("无法确认卸载状态") }
  let result = run(home + "/ntfs-3g.probe", ["--readwrite", m.node]).code
  guard result == 0 else {
    let message: [Int32: String] = [
      13: "文件系统或设备异常", 14: "访问被拒或 Windows 休眠", 15: "上次未安全推出", 16: "设备被占用", 19: "访问被拒",
    ]
    return restore(message[result] ?? "未通过 NTFS 检查（\(result)）")
  }
  guard same(), freeDevice(), loggedIn(), stamp(controls + "/pause") == nil else {
    return restore("已暂停")
  }
  guard libraryReady() else { return restore("驱动库已变化") }
  guard !denied(m.node) else { return restore("访问被拒") }
  guard makeTarget(m.target) == 0 else { return restore("挂载位置被占用") }
  created = true
  let opts =
    "volname=\(m.name),local,norecover,noatime,windows_names,streams_interface=openxattr,auto_xattr,auto_cache,big_writes,default_permissions,nodev,nosuid,noexec,allow_other,uid=\(owner),gid=\(group),dmask=0077,fmask=0177"
  guard same() else {
    dropTarget(m.target)
    return unplugged
  }
  let status = run(home + "/ntfs-3g", ["-o", opts, m.node, m.target]).code
  if status == 0 {
    for _ in 0..<30 {
      if let cur = current(), cur.driver, cur.target == m.target {
        if cur.ro { return "驱动已限制为只读" }
        let info = plist(["info", "-plist", m.dev])
        guard same(), current()?.target == m.target else { return changed }
        guard volumeBytes(info) > 0 else { return "容量读取异常，请停止写入并安全推出" }
        return "已启用读写"
      }
      usleep(100000)
    }
  }
  return restore("驱动未能启用读写（\(status)）")
}
#if !SIMULATION
  func tests() {
    let m = Mount(node: "/dev/disk23s1", target: "/Volumes/新硬盘 1", fs: "ntfs", ro: true)
    let info: Info = [
      "DeviceNode": m.node, "Internal": false, "WritableMedia": true, "WritableVolume": false,
      "FilesystemType": "ntfs", "MountPoint": m.target,
    ]
    precondition(eligible(info, m))
    for (k, v)
      in ([
        "Internal": true, "WritableVolume": true, "WritableMedia": false, "OSInternalMedia": true,
        "RAIDSlice": true, "BusProtocol": "Disk Image", "FilesystemType": "exfat",
        "DeviceNode": "/dev/disk2s1",
      ] as Info)
    {
      var a = info
      a[k] = v
      precondition(!eligible(a, m))
    }
    for path in [
      "/Volumes/../a", "/Volumes/..", "/Volumes/", "/tmp/disk", "/Volumes/E,exec", "/Volumes/E\n",
    ] { precondition(!safe(path)) }

    precondition(volumeBytes(["Size": Int64(5_000_000_000_000), "TotalSize": Int64(0)]) == 0)
    precondition(volumeBytes(["FreeSpace": Int64(0), "TotalSize": Int64(100)]) == 100)
    precondition(volumeBytes([:]) == 0)
    let data = Data([1])
    precondition(!compatibleLibrary(version: "5.1.1", installed: data, bundled: data))
    precondition(!compatibleLibrary(version: "5.5.0", installed: data, bundled: data))
    precondition(!compatibleLibrary(version: "5.6.0", installed: data, bundled: Data([2])))
    precondition(compatibleLibrary(version: "5.6.0", installed: data, bundled: data))
    print("Policy checks OK")
  }
  @main struct Daemon {
    static func main() {
      if CommandLine.arguments == [CommandLine.arguments[0], "--check"] {
        tests()
        return
      }
      guard getuid() == 0, CommandLine.arguments.count == 1,
        CommandLine.arguments[0] == home + "/NTFSService"
      else { exit(64) }
      guard configuredOwner() != nil else { exit(65) }
      chdir("/")
      umask(0o022)
      var seen = [String: UInt64]()
      var results = [String: String]()
      var retry = stamp(controls + "/retry")
      var last = Date.distantPast
      var published = Data()
      var wasPaused = false
      while true {
        autoreleasepool {
          let paused = stamp(controls + "/pause") != nil
          let trigger = stamp(controls + "/retry")
          if trigger != retry || (wasPaused && !paused) {
            seen.removeAll()
            results.removeAll()
          }
          retry = trigger
          wasPaused = paused
          let active = mounts()
          let nodes = Set(active.map { $0.node })
          seen = seen.filter { nodes.contains($0.key) }
          results = results.filter { nodes.contains($0.key) }
          if !paused && active.contains(where: { $0.candidate }) && loggedIn() {
            var disks: Set<String>?
            for m in active where m.candidate {
              guard let id = registryID(m.dev), seen[m.node] != id else { continue }
              if disks == nil { disks = external() }
              guard disks?.contains(m.dev) == true else { continue }
              let d = plist(["info", "-plist", m.dev])
              guard eligible(d, m) else { continue }
              seen[m.node] = id
              // Publish progress while macOS removes the transient read-only mount.
              let progress: Info = [
                "version": "1.2.1", "paused": false, "results": results, "processing": m.node,
              ]
              if let data = try? JSONSerialization.data(withJSONObject: progress) {
                try? data.write(to: URL(fileURLWithPath: heartbeat), options: .atomic)
                published = Data()
              }
              results[m.node] = take(m, id)
            }
          }
          let object: Info = [
            "version": "1.2.1", "results": results, "paused": paused,
            "pid": ProcessInfo.processInfo.processIdentifier,
          ]
          if let data = try? JSONSerialization.data(withJSONObject: object, options: .sortedKeys),
            data != published || Date().timeIntervalSince(last) > 30
          {
            do {
              try data.write(to: URL(fileURLWithPath: heartbeat), options: .atomic)
              published = data
              last = Date()
            } catch {}
          }
        }
        sleep(3)
      }
    }
  }

#endif
