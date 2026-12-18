import AppKit
import CryptoKit
import SwiftUI

private let teal = Color(red: 0.03, green: 0.53, blue: 0.55)
private let installName = "NTFS 自动挂载服务"
private let removeName = "卸载自动挂载服务"
struct DiskRow: Identifiable {
  var m: Mount
  var id: String { m.node }
  var bytes: Int64
  var free: Int64?
  var capacity: String {
    guard bytes > 0 else { return "容量读取异常，请停止写入并安全推出" }
    let total = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .decimal)
    guard let free else { return total }
    return "可用 " + ByteCountFormatter.string(fromByteCount: free, countStyle: .decimal) + " / "
      + total
  }
  var media: UInt64?
}
@MainActor final class StateModel: ObservableObject {
  @Published var disks = [DiskRow]()
  @Published var active = false
  @Published var installed = false
  @Published var paused = false
  @Published var results = [String: String]()
  @Published var busy = false
  @Published var scanning = false
  @Published var serviceVersion = ""
  @Published var fuse = false
  @Published var message = ""
  @Published var fuseVersion = ""
  private var requestedRetry: (media: Set<UInt64>, date: Date)?
  private var signature = ""
  private var lastScan = Date.distantPast
  private var requestAt = Date.distantPast
  func refresh() {
    let fusePath = "/Library/Filesystems/macfuse.fs/Contents"
    fuseVersion =
      (NSDictionary(contentsOfFile: fusePath + "/Info.plist")?["CFBundleVersion"] as? String) ?? ""
    fuse =
      fuseVersion.compare("5.5.0", options: .numeric) != .orderedAscending
      && fm.fileExists(atPath: fusePath + "/Extensions/26/macfuse.kext")
      && fm.fileExists(atPath: "/usr/local/lib/libfuse.2.dylib")
    installed = fm.fileExists(atPath: home + "/NTFSService")
    paused = stamp(controls + "/pause") != nil
    var status = Info()
    var online = false
    if installed, let attr = try? fm.attributesOfItem(atPath: heartbeat),
      let changed = attr[.modificationDate] as? Date,
      let uid = attr[.ownerAccountID] as? Int, uid == 0, Date().timeIntervalSince(changed) < 75,
      let data = try? Data(contentsOf: URL(fileURLWithPath: heartbeat)),
      let dict = try? JSONSerialization.jsonObject(with: data) as? Info
    {
      status = dict
      online = true
    }
    active = online
    serviceVersion = status["version"] as? String ?? (online ? "1.0" : "—")
    busy = status["processing"] != nil
    results = (status["results"] as? [String: String] ?? [:]).mapValues { text in
      if text.hasPrefix("Windows 处于休眠状态") {
        return "访问被拒或 Windows 休眠。请检查 NTFSService 权限，或在 Windows 完全关机后重试。"
      }
      return text
    }
    if Date().timeIntervalSince(requestAt) > 6 { message = "" }
    let volumes = mounts().filter { $0.candidate || $0.driver }
    let key = volumes.map { $0.node + $0.target + $0.fs + String($0.ro) }.joined(separator: "|")
    guard !scanning,
      signature != key || (!volumes.isEmpty && Date().timeIntervalSince(lastScan) > 10)
    else { return }
    signature = key
    scanning = true
    lastScan = Date()
    Task {
      let rows = await Task.detached(priority: .utility) {
        if volumes.isEmpty { return [DiskRow]() }
        let ext = external()
        return volumes.compactMap { v -> DiskRow? in
          guard ext.contains(v.dev) else { return nil }
          let d = plist(["info", "-plist", v.dev])
          guard d["FilesystemType"] as? String == "ntfs" && d["Internal"] as? Bool == false else {
            return nil
          }
          let bytes = volumeBytes(d)
          let free = d["FreeSpace"] as? Int64
          return DiskRow(m: v, bytes: bytes, free: free, media: registryID(v.dev))
        }
      }.value
      disks = rows
      scanning = false
    }
  }
  func say(_ str: String) {
    requestAt = Date()
    message = str
  }
  func openPackage(_ name: String) {
    if installed && (busy || disks.contains(where: { $0.m.driver })) {
      say("请先推出使用中的 NTFS 硬盘。")
      return
    }
    guard let u = Bundle.main.url(forResource: name, withExtension: "pkg"),
      let data = try? Data(contentsOf: u),
      SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == digests[name]
    else {
      say("安装包未通过完整性检查，已停止。")
      return
    }
    if NSWorkspace.shared.open(u) { say("请在系统安装器中完成授权。") } else { say("无法打开系统安装器。") }
  }
  func eject(_ row: DiskRow) {
    guard let id = row.media, registryID(row.m.dev) == id,
      mounts().contains(where: { $0.node == row.m.node && $0.target == row.m.target })
    else {
      say("连接状态已变化，请重新选择硬盘。")
      refresh()
      return
    }
    do {
      try NSWorkspace.shared.unmountAndEjectDevice(at: URL(fileURLWithPath: row.m.target))
      say("已推出 " + row.m.name)
      refresh()
    } catch { say("未能推出，请先关闭占用这块硬盘的程序。") }
  }
  func pauseOrResume() {
    let u = URL(fileURLWithPath: controls + "/pause")
    do {
      if paused { try fm.removeItem(at: u) } else { try Data().write(to: u, options: .atomic) }
      refresh()
    } catch { say("未能切换，请检查后台服务。") }
  }
  func showService() {
    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: home + "/NTFSService")])
  }
  func checkPermission() {
    guard installed else { return }
    let readOnly = disks.filter { $0.m.ro }
    requestedRetry = nil
    if active && !busy && !paused && !readOnly.isEmpty
      && readOnly.allSatisfy({ $0.media != nil && results[$0.m.node]?.contains("访问被拒") == true })
    {
      requestedRetry = (Set(readOnly.compactMap { $0.media }), Date())
    }
    showService()
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { visit(privacy) }
  }
  func returnedToApp() {
    refresh()
    guard let pending = requestedRetry else { return }
    requestedRetry = nil
    let current = mounts().filter { $0.candidate }
    let ids = Set(current.compactMap { registryID($0.dev) })
    guard Date().timeIntervalSince(pending.date) < 600, active, !busy, !paused,
      current.count == ids.count, ids == pending.media,
      current.allSatisfy({ results[$0.node]?.contains("访问被拒") == true })
    else { return }
    retry()
  }
  func retry() {
    do {
      try Data().write(to: URL(fileURLWithPath: controls + "/retry"), options: .atomic)
      say("已请求重新检查只读硬盘。")
      signature = ""
    } catch { say("请先启用后台服务。") }
    refresh()
  }
}

private let privacy = "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
private let loginItems = "x-apple.systempreferences:com.apple.LoginItems-Settings.extension"
private let fullInstaller = "https://github.com/macfuse/macfuse/releases/tag/macfuse-5.5.0"
private let fuseGuide = "https://github.com/macfuse/macfuse/wiki/Getting-Started"
private let guideURL = "https://github.com/ColyFu/ntfs-assistant#readme"
private func visit(_ value: String) {
  if let url = URL(string: value) { NSWorkspace.shared.open(url) }
}

struct SetupStep: View {
  let number: Int, done: Bool, title: String, detail: String, action: String
  let perform: () -> Void
  var body: some View {
    HStack(spacing: 13) {
      Image(systemName: done ? "checkmark.circle.fill" : "\(number).circle")
        .font(.title2).foregroundStyle(done ? teal : .secondary)
      VStack(alignment: .leading, spacing: 4) {
        Text(title).font(.headline)
        Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(
          horizontal: false, vertical: true)
      }
      Spacer()
      Button(action, action: perform).buttonStyle(.bordered)
    }.frame(minHeight: 55)
  }
}
struct Setup: View {
  @ObservedObject var model: StateModel
  @Environment(\.dismiss) var dismiss
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("安装与权限").font(.title2.bold())
      SetupStep(
        number: 1, done: model.fuse, title: "macFUSE",
        detail: model.fuse
          ? "已检测到 " + model.fuseVersion + "。首次挂载如需批准内核扩展，请按官方指南操作。"
          : "需要 macFUSE 5.5.0 或更高版本。升级后重新安装后台服务。",
        action: model.fuse ? "官方指南" : "获取 macFUSE"
      ) { visit(model.fuse ? fuseGuide : fullInstaller) }
      Divider()
      SetupStep(
        number: 2, done: model.active, title: "后台服务",
        detail: model.active
          ? "版本 " + model.serviceVersion + " 正在运行。关闭窗口不影响挂载。" : "首次安装需管理员授权，服务仅在安装账户登录时处理硬盘。",
        action: model.installed ? "登录项设置" : "安装服务"
      ) {
        if model.installed { visit(loginItems) } else { model.openPackage(installName) }
      }.disabled(!model.fuse)
      Divider()
      SetupStep(
        number: 3,
        done: model.disks.contains(where: { !$0.m.ro && $0.bytes > 0 && model.results[$0.m.node] == "已启用读写" }),
        title: "仅在访问被拒时检查权限",
        detail: "将定位 NTFSService 并打开系统设置。完全磁盘访问权限覆盖本机受保护文件，仅在信任时开启。返回后会自动重试符合条件的硬盘。",
        action: "检查权限"
      ) { model.checkPermission() }.disabled(!model.installed)
      Divider()
      HStack {
        Button("查看安装指南") { visit(guideURL) }.buttonStyle(.link)
        Spacer()
        Button("完成") { dismiss() }.keyboardShortcut(.defaultAction)
      }
    }.padding(24).frame(width: 540)
  }
}
struct VolumeCard: View {
  let row: DiskRow
  @ObservedObject var model: StateModel
  let eject: () -> Void
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 12) {
        Image(systemName: "externaldrive.fill").font(.system(size: 23)).foregroundStyle(.secondary)
        Text(row.m.name).font(.system(size: 16, weight: .semibold)).lineLimit(1).truncationMode(
          .middle)
        Text(row.bytes <= 0 ? "挂载异常" : (row.m.ro ? "只读" : "可读写")).font(.caption.bold()).padding(.horizontal, 9).padding(
          .vertical, 4
        )
        .foregroundStyle((row.bytes <= 0 || row.m.ro) ? Color.orange : teal).background(
          ((row.bytes <= 0 || row.m.ro) ? Color.orange : teal).opacity(0.11), in: Capsule())
        Spacer()
        Button("打开") { NSWorkspace.shared.open(URL(fileURLWithPath: row.m.target)) }.help("在访达中打开").disabled(row.bytes <= 0)
        Button(action: eject) { Image(systemName: "eject.fill") }.buttonStyle(.borderless)
          .accessibilityLabel("安全推出").help("安全推出这块硬盘")
      }
      if let free = row.free, row.bytes > 0 {
        ProgressView(value: min(1, max(0, 1 - Double(free) / Double(row.bytes)))).tint(teal)
      }
      HStack {
        Text("NTFS")
        Spacer()
        Text(row.capacity)
      }.font(.callout).foregroundStyle(.secondary)
      if row.m.ro, let why = model.results[row.m.node] {
        HStack {
          Text(why).font(.callout).foregroundStyle(.secondary).fixedSize(
            horizontal: false, vertical: true)
          Spacer()
          if why.contains("访问被拒") {
            Button("检查权限") { model.checkPermission() }.buttonStyle(.link)
              .help("定位 NTFSService 并打开系统设置，返回后自动重试符合条件的硬盘")
          } else if why.contains("驱动未能") {
            Button("扩展指南") { visit(fuseGuide) }.buttonStyle(.link)
          }
        }
      }
    }.padding(16).background(.background, in: RoundedRectangle(cornerRadius: 14))
  }
}

struct Panel: View {
  @StateObject private var model = StateModel()
  @State private var setup = false
  @State private var remove = false
  @State private var confirm: DiskRow?
  let timer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()
  var heading: String {
    if !model.fuse { return "需要安装或修复 macFUSE" }
    if !model.installed { return "启用自动读写" }
    if !model.active { return "等待后台服务启动" }
    if model.busy { return "正在挂载，请勿拔盘" }
    return model.paused ? "自动挂载已暂停" : "自动挂载已开启"
  }
  var note: String {
    if !model.fuse { return "完整版 PKG 已包含 macFUSE、助手和后台服务。" }
    if !model.installed { return "已检测到 macFUSE。安装服务后，插盘无需重复输密码。" }
    if !model.active { return "如未自动启动，请在系统登录项中允许后台运行。" }
    if model.busy { return "挂载期间，硬盘可能暂时从访达中消失。" }
    return model.paused ? "开启后会尝试切换所有符合条件的外接 NTFS 盘。" : "关闭窗口后仍会自动处理新接入的 NTFS 硬盘。"
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack(spacing: 12) {
        Image(nsImage: NSApplication.shared.applicationIconImage).resizable().frame(
          width: 54, height: 54)
        VStack(alignment: .leading, spacing: 3) {
          Text("NTFS 助手").font(.system(size: 22, weight: .semibold))
          Text("外接硬盘管理  ·  1.2.1").font(.callout).foregroundStyle(.secondary)
        }
        Spacer()
        Button("安装与权限") { setup = true }
        Menu {
          Button("使用说明") { visit(guideURL) }
          if model.installed {
            Divider()
            Button("在访达中显示后台程序") {
              model.showService()
            }
            Button("重新安装服务…") { model.openPackage(installName) }.disabled(!model.fuse)
            Button("卸载后台服务…", role: .destructive) { remove = true }
          }
        } label: {
          Image(systemName: "ellipsis.circle")
        }.menuStyle(.borderlessButton).fixedSize()
      }
      HStack(spacing: 12) {
        if model.busy {
          ProgressView().controlSize(.small)
        } else {
          Image(
            systemName: model.active && !model.paused ? "checkmark.circle.fill" : "power.circle"
          )
          .font(.system(size: 25)).foregroundStyle(
            model.active && !model.paused ? teal : Color.secondary)
        }
        VStack(alignment: .leading, spacing: 4) {
          Text(heading).font(.headline)
          Text(note).font(.callout).foregroundStyle(.secondary).fixedSize(
            horizontal: false, vertical: true)
        }
        Spacer(minLength: 4)
        if !model.fuse {
          Button("获取 macFUSE") { visit(fullInstaller) }.buttonStyle(.borderedProminent)
        } else if model.active {
          Toggle("", isOn: Binding(get: { !model.paused }, set: { _ in model.pauseOrResume() }))
            .toggleStyle(.switch).tint(teal).labelsHidden().accessibilityLabel("自动挂载").disabled(
              model.busy)
        } else if model.installed {
          Button("系统设置") { visit(loginItems) }
        } else {
          Button("安装并启用") { model.openPackage(installName) }.buttonStyle(.borderedProminent)
        }
      }.padding(16).background(teal.opacity(0.09), in: RoundedRectangle(cornerRadius: 14))
      HStack {
        Text("外接 NTFS 硬盘").font(.headline)
        if model.scanning { ProgressView().controlSize(.small) }
        Spacer()
        if model.active && !model.paused && model.disks.contains(where: { $0.m.ro }) {
          Button("重试") { model.retry() }.disabled(model.busy).help("重试当前的只读硬盘")
        }
      }.frame(height: 22)
      ScrollView {
        VStack(spacing: 10) {
          if model.disks.isEmpty {
            VStack(spacing: 10) {
              Image(systemName: "externaldrive.badge.plus").font(.system(size: 26))
              Text(model.busy || model.scanning ? "正在检查硬盘…" : "等待接入 NTFS 硬盘")
            }.frame(maxWidth: .infinity, minHeight: 118).foregroundStyle(.secondary)
          }
          ForEach(model.disks) { disk in
            VolumeCard(row: disk, model: model, eject: { confirm = disk }).disabled(model.busy)
          }
        }.padding(.trailing, 2)
      }.frame(height: model.disks.count > 1 ? 274 : (model.disks.first?.m.ro == true ? 178 : 118))
      Divider()
      HStack(spacing: 6) {
        Image(systemName: model.message.isEmpty ? "checkmark.shield" : "info.circle")
        Text(model.message.isEmpty ? "异常卷不会强制写入。请在安全推出后再拔盘。" : model.message)
        Spacer()
      }.font(.callout).foregroundStyle(.secondary)
    }.padding(.horizontal, 24).padding(.vertical, 22).frame(width: 568)
      .onAppear { model.refresh() }
      .onReceive(timer) { _ in model.refresh() }
      .onReceive(
        NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
      ) { _ in
        model.returnedToApp()
      }
      .sheet(isPresented: $setup) { Setup(model: model) }
      .alert("卸载自动挂载服务？", isPresented: $remove) {
        Button("取消", role: .cancel) {}
        Button("打开卸载程序", role: .destructive) { model.openPackage(removeName) }
      } message: {
        Text("请先安全推出 NTFS 硬盘。卸载后会保留 macFUSE 和管理应用。")
      }
      .alert(
        "安全推出硬盘？", isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }),
        presenting: confirm
      ) { row in
        Button("取消", role: .cancel) {}
        Button("推出") { model.eject(row) }
      } message: { row in
        Text("将推出「" + row.m.name + "」所在设备及其所有分区。请先保存文件。")
      }
  }
}
final class Delegate: NSObject, NSApplicationDelegate {
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
  func applicationDidFinishLaunching(_ notification: Notification) {
    NSApp.activate(ignoringOtherApps: true)
  }
}
@main struct NTFSAssistant: App {
  @NSApplicationDelegateAdaptor(Delegate.self) var delegate
  var body: some Scene {
    Window("NTFS 助手", id: "main") { Panel() }.windowResizability(.contentSize).windowStyle(
      .hiddenTitleBar)
  }
}
