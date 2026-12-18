import Foundation

var state = "ro"
var scenario = ""
var probeCount = 0
var wrote = false
var recovered = false
let v = Mount(node: "/dev/disk701s1", target: "/Volumes/演练 1", fs: "ntfs", ro: true)
func libraryReady() -> Bool { scenario != "outdated" && !(scenario == "changed" && state == "off") }
func denied(_ d: String) -> Bool { scenario == "denied" }
func configuredOwner() -> (uid_t, gid_t)? { (712, 83) }
func sameMedia() -> Bool { !(scenario == "swapped" && state == "off") }
func registryID(_ dev: String) -> UInt64? { sameMedia() ? 10 : 11 }
func mounts() -> [Mount] {
  if state == "ro" { return [v] }
  if state == "off" { return [] }
  return [Mount(node: v.node, target: v.target, fs: "macfuse", ro: state == "fallback")]
}
func loggedIn() -> Bool { scenario != "loggedout" }
func stamp(_ path: String) -> String? { scenario == "paused" ? "1" : nil }
func makeTarget(_ path: String) -> Int { scenario == "pathTaken" ? -1 : 0 }
func dropTarget(_ path: String) {}
func plist(_ args: [String]) -> Info {
  var info: Info = [
    "DeviceNode": v.node, "Internal": scenario == "internal", "WritableMedia": true,
    "WritableVolume": false, "FilesystemType": scenario == "exfat" ? "exfat" : "ntfs",
  ]
  if state == "ro" { info["MountPoint"] = v.target }
  if state == "rw" { info["TotalSize"] = Int64(scenario == "zero" ? 0 : 512) }
  return info
}
func run(_ bin: String, _ args: [String]) -> (code: Int32, data: Data) {
  if bin == diskutil && args == ["unmount", v.dev] {
    if scenario == "busy" { return (1, Data()) }
    state = "off"
  } else if bin == diskutil && args == ["mount", "readOnly", v.dev] {
    precondition(sameMedia() && state == "off")
    recovered = true
    state = "ro"
  } else if bin == home + "/ntfs-3g.probe" {
    precondition(state == "off" && sameMedia())
    probeCount += 1
    return (["dirty": 15, "sleep": 14, "damaged": 13][scenario] ?? 0, Data())
  } else if bin == home + "/ntfs-3g" {
    precondition(
      sameMedia() && state == "off" && args[1].contains("uid=712,gid=83")
        && args[1].contains("norecover") && args[1].contains("noexec")
        && !args[1].contains("remove_hiberfile"))
    if scenario == "error" { return (1, Data()) }
    state = scenario == "fallback" ? "fallback" : "rw"
    wrote = (state == "rw")
  } else {
    fatalError("unexpected call")
  }
  return (0, Data())
}
for item in [
  "ok", "outdated", "changed", "zero", "denied", "internal", "exfat", "busy", "swapped", "dirty", "sleep", "damaged", "loggedout",
  "paused", "pathTaken", "error", "fallback",
] {
  state = "ro"
  scenario = item
  probeCount = 0
  wrote = false
  recovered = false
  let status = take(v, 10)
  precondition(wrote == (item == "ok" || item == "zero"))
  if item == "zero" { precondition(status.contains("容量读取异常")) }
  if item == "outdated" { precondition(probeCount == 0 && state == "ro") }
  if item == "ok" { precondition(status == "已启用读写") }
  precondition(recovered == ["changed", "dirty", "sleep", "damaged", "pathTaken", "error"].contains(item))
  if item == "denied" { precondition(probeCount == 0 && state == "ro") }
  print("PASS", item, status)
}
