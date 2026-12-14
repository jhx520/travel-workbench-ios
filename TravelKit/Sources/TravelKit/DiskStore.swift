import Foundation

/* ============================================================
 * DiskStore —— 本地快照（离线可用的底座）
 *
 * 目前 App 的数据只活在内存里：断网冷启动是空白，进程被杀改动就没了。
 * 出门旅行恰恰是最没网的时候，所以先落地最要紧的一件事：
 * 把「最后一份 payload」写到磁盘，启动时先读它。
 *
 * 为什么不做「变更队列」：
 *   写入接口是整份 payload 的 PUT（带 rev），没有字段级增量。
 *   所以离线期间攒多少笔，本质上都是「本地这一份 doc 还没推上去」——
 *   一个 dirty 标记就够，不需要按操作排队。恢复网络时整份重推，
 *   再用 rev 撞一下 409 走三方合并，语义和在线时完全一致。
 *
 * 为什么同时存 base：
 *   409 合并需要「上一次已知的服务端那份」做 base。
 *   如果只存本地 doc，离线改过之后 base 就丢了，合并会退化成
 *   「谁都不信」，把别的设备的改动整段覆盖掉。所以干净时把
 *   payload 和 base 存成同一份，脏了只改 payload，base 保持不动。
 * ============================================================ */

public struct Snapshot: Codable, Equatable, Sendable {
  public var rev: Int
  /// 本地当前这份（可能含未推送的改动）
  public var payload: PayloadDocument
  /// 上一次已知的服务端那份，三方合并的 base；没拿到过就是 nil
  public var base: PayloadDocument?
  /// 本地有改动还没推上去
  public var dirty: Bool
  public var shared: Bool
  public var updatedAt: Date

  public init(
    rev: Int,
    payload: PayloadDocument,
    base: PayloadDocument? = nil,
    dirty: Bool = false,
    shared: Bool = false,
    updatedAt: Date = Date()
  ) {
    self.rev = rev
    self.payload = payload
    self.base = base
    self.dirty = dirty
    self.shared = shared
    self.updatedAt = updatedAt
  }
}

public final class DiskStore {

  private let directory: URL
  private let fileURL: URL

  private static var encoder: JSONEncoder = {
    let e = JSONEncoder()
    e.dateEncodingStrategy = .iso8601
    /* 键排序：同样的数据写出来的字节稳定，便于排查与备份比对 */
    e.outputFormatting = [.sortedKeys]
    return e
  }()

  private static var decoder: JSONDecoder = {
    let d = JSONDecoder()
    d.dateDecodingStrategy = .iso8601
    return d
  }()

  public init(directory: URL) {
    self.directory = directory
    self.fileURL = directory.appendingPathComponent("snapshot.json", isDirectory: false)
  }

  public var path: String { fileURL.path }

  /* ---------- 读 ---------- */

  /// 启动时同步读：要赶在首帧之前拿到数据，不能 async
  public func load() -> Snapshot? {
    guard let data = try? Data(contentsOf: fileURL) else { return nil }
    guard let snap = try? Self.decoder.decode(Snapshot.self, from: data) else {
      /* 解码失败多半是被写坏了（断电 / 磁盘满）。留着它没用，
         删掉比每次启动都失败好 —— 服务端那份还在。 */
      try? FileManager.default.removeItem(at: fileURL)
      return nil
    }
    return snap
  }

  /* ---------- 写 ---------- */

  /// 原子写：先落临时文件再替换，中途被杀不会留下半截 JSON
  public func save(_ snapshot: Snapshot) throws {
    try FileManager.default.createDirectory(
      at: directory, withIntermediateDirectories: true
    )
    let data = try Self.encoder.encode(snapshot)
    try data.write(to: fileURL, options: [.atomic])
  }

  public func remove() {
    try? FileManager.default.removeItem(at: fileURL)
  }

  /* ---------- 便捷 ---------- */

  /// 把干净状态记成一份（拉取或推送成功后调用）
  public func saveClean(rev: Int, payload: PayloadDocument,
                        shared: Bool, at date: Date = Date()) throws {
    try save(Snapshot(rev: rev, payload: payload, base: payload,
                      dirty: false, shared: shared, updatedAt: date))
  }

  /// 只标脏，不动 base —— 合并还得靠它
  public func saveDirty(from previous: Snapshot?, rev: Int,
                        payload: PayloadDocument, shared: Bool,
                        at date: Date = Date()) throws {
    try save(Snapshot(rev: rev, payload: payload, base: previous?.base,
                      dirty: true, shared: shared, updatedAt: date))
  }
}
