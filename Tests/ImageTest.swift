import Foundation

@main struct Verify {
  static func main() {
    precondition(getuid() != 0)
    let path = fm.currentDirectoryPath
    let img = path + "/private-check.img"
    let mount = path + "/scratch"
    let driver = path + "/ntfs-3g"
    precondition(fm.fileExists(atPath: img) && !mounts().contains { $0.target == mount })
    precondition(run(driver + ".probe", ["--readwrite", img]).code == 0)
    let opts =
      "volname=Check NTFS,local,norecover,noatime,windows_names,streams_interface=openxattr,auto_xattr,auto_cache,big_writes,default_permissions,nodev,nosuid,noexec,uid=\(getuid()),gid=\(getgid()),dmask=0077,fmask=0177"
    func attach() {
      precondition(run(driver, ["-o", opts, img, mount]).code == 0)
      for _ in 0..<40 {
        if mounts().contains(where: { $0.target == mount && $0.fs == "macfuse" && !$0.ro }) {
          return
        }
        usleep(100000)
      }
      fatalError("Mount timeout")
    }
    func detach() { precondition(run("/sbin/umount", [mount]).code == 0) }
    let f = URL(fileURLWithPath: mount + "/中文内容验证.bin")
    let chunk = Data(repeating: 173, count: 1_048_576)
    attach()
    try! chunk.write(to: f, options: .withoutOverwriting)
    detach()
    attach()
    let got = try! Data(contentsOf: f)
    precondition(chunk == got)
    try! fm.removeItem(at: f)
    detach()
    print("Verified private dependency chain, write and remount. No physical disk touched.")
  }
}
