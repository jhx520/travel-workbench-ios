import Foundation
import Observation
import TravelKit

/* ============================================================
 * AppModel —— 会话 + 数据 + 同步
 *
 * 关键取舍：本地是「真源」，服务端是「同步目标」。
 * 断网、401、409 都不能让界面变空 —— 拿旧的 doc 继续渲染，
 * 只把状态条改成「未同步」，比白屏加一句「网络错误」有用得多。
 * ============================================================ */
@MainActor
@Observable
final class AppModel {

  enum Phase: Equatable {
    case launching
    case login
    case ready
  }

  private let api = APIClient()
  private let defaults = UserDefaults.standard
  private let store: DiskStore

  /* ---------- 会话 ---------- */
  var phase: Phase = .launching
  var serverText: String
  var username: String
  var password: String = ""
  var offline = false

  /* ---------- 状态条 ---------- */
  var busy = false
  var notice: String?
  var serverVersion: String?
  var isSynced = false
  var lastSync: Date?
  var conflictCount = 0
  /// 有本地改动还没推上去（改动先落盘，再推服务端）
  private(set) var dirty = false
  /// 磁盘上有可用数据 —— 决定断网时是进 tab 还是回登录页
  private(set) var hasCache = false
  /// Cookie 过期（7 天固定、不续期）。有本地数据时不踢回登录页，
  /// 只提示「推不上去」—— 在路上被登出比看起来旧一点糟得多。
  private(set) var needsSignIn = false

  /* ---------- 数据 ---------- */
  var doc = PayloadDocument()
  var rev = 0
  var shared = false

  /// 上一次已知的「服务端那份」，三方合并的 base
  private var baseDoc: PayloadDocument?
  /// 最近一次落盘的快照（只为拿它的 base，不参与渲染）
  private var snapshot: Snapshot?

  init() {
    let support = FileManager.default
      .urls(for: .applicationSupportDirectory, in: .userDomainMask).first
      ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
    store = DiskStore(directory: support.appendingPathComponent("TravelWorkbench", isDirectory: true))

    serverText = defaults.string(forKey: "serverURL") ?? ""
    username = defaults.string(forKey: "username") ?? ""

    /* 同步读盘：要赶在首帧之前拿到数据，不能 async */
    if let snap = store.load() {
      snapshot = snap
      doc = snap.payload
      rev = snap.rev
      shared = snap.shared
      dirty = snap.dirty
      baseDoc = snap.base
      isSynced = !snap.dirty
      lastSync = snap.updatedAt
      hasCache = true
    }
  }

  /* ---------- 启动 ---------- */
  func bootstrap() async {
    /* 有本地数据就先上界面：飞机上、山里、境外没卡，都是这个场景。
       「先渲染再同步」比「同步成功才渲染」更接近一个能带出门的工具。 */
    if hasCache { phase = .ready }

    guard !serverText.isEmpty else {
      if !hasCache { phase = .login }
      return
    }

    do {
      try await api.setBase(serverText)
      _ = try? await api.health()
      /* 上次有没推上去的改动：先推再拉。顺序反了会把本地改动拉没。 */
      if dirty { await push() }
      try await refresh()
      offline = false
      needsSignIn = false
      phase = .ready
    } catch APIError.unauthorized {
      needsSignIn = true
      isSynced = false
      notice = "登录已过期，改动会先存在本地"
      phase = hasCache ? .ready : .login
    } catch {
      notice = (error as? LocalizedError)?.errorDescription
      if hasCache {
        /* 连不上但数据在：留在 tab 里继续用，状态条显示待同步 */
        isSynced = false
        phase = .ready
      } else {
        phase = .login
      }
    }
  }

  /* ---------- 测试连接 ---------- */
  func testConnection() async {
    busy = true
    notice = nil
    do {
      try await api.setBase(serverText)
      serverVersion = try await api.health()
      notice = "连接成功 · 服务端 \(serverVersion ?? "")"
    } catch {
      notice = (error as? LocalizedError)?.errorDescription ?? "连接失败"
    }
    busy = false
  }

  /* ---------- 登录 ---------- */
  func signIn() async {
    busy = true
    notice = nil
    let previousUser = defaults.string(forKey: "username") ?? ""
    do {
      try await api.setBase(serverText)
      try await api.login(username: username, password: password)
      /* 换了账号：磁盘上那份是别人的数据，先清掉再看服务端的 */
      if !previousUser.isEmpty && previousUser != username {
        store.remove()
        snapshot = nil
        baseDoc = nil
        doc = PayloadDocument()
        rev = 0
        shared = false
        dirty = false
        hasCache = false
        isSynced = false
      }
      defaults.set(serverText, forKey: "serverURL")
      defaults.set(username, forKey: "username")
      password = ""
      try await refresh()
      offline = false
      needsSignIn = false
      phase = .ready
    } catch {
      notice = (error as? LocalizedError)?.errorDescription ?? "登录失败"
    }
    busy = false
  }

  func useOffline() {
    offline = true
    phase = .ready
  }

  func signOut() async {
    await api.logout()
    store.remove()
    snapshot = nil
    baseDoc = nil
    doc = PayloadDocument()
    rev = 0
    shared = false
    isSynced = false
    dirty = false
    hasCache = false
    needsSignIn = false
    conflictCount = 0
    lastSync = nil
    phase = .login
  }

  /* ---------- 同步 ---------- */
  func refresh() async throws {
    /* 还脏着就先推：直接拉会把离线记的账顶掉 */
    if dirty { await push() }

    do {
      switch try await api.fetchData() {
      case .notModified:
        isSynced = true
        lastSync = .now
        /* 304 说明服务端那份就是我们这份的祖先，本地没改动才算干净 */
        if !dirty { persistClean() }
      case .fresh(let envelope):
        if dirty {
          /* 推没成功还脏着：合并进新版本，保住本地改动，等下次再推 */
          let outcome = PayloadMerge.merge(base: baseDoc, local: doc, remote: envelope.payload)
          doc = outcome.document
          baseDoc = envelope.payload
          rev = envelope.rev
          shared = envelope.shared
          conflictCount = outcome.conflicts.count
          isSynced = false
          lastSync = .now
          persistDirty()
        } else {
          doc = envelope.payload
          baseDoc = envelope.payload
          rev = envelope.rev
          shared = envelope.shared
          isSynced = true
          conflictCount = 0
          lastSync = .now
          persistClean()
        }
      }
    } catch APIError.unauthorized {
      needsSignIn = true
      isSynced = false
      if !hasCache { phase = .login }
      throw APIError.unauthorized
    }
  }

  /// 推一次；遇到 409 先三方合并再重试一次
  func push() async {
    /* 先落盘再推：推的途中进程被杀，改动也不会丢 */
    persistDirty()
    guard !offline else { return }
    busy = true
    defer { busy = false }
    do {
      rev = try await api.save(payload: doc, rev: rev)
      baseDoc = doc
      isSynced = true
      needsSignIn = false
      lastSync = .now
      persistClean()
    } catch APIError.conflict(let remote) {
      let outcome = PayloadMerge.merge(base: baseDoc, local: doc, remote: remote.payload)
      doc = outcome.document
      baseDoc = remote.payload
      rev = remote.rev
      conflictCount = outcome.conflicts.count
      /* 合并结果再推一次；还冲突就停下来，让用户看到提示 */
      do {
        rev = try await api.save(payload: doc, rev: rev)
        baseDoc = doc
        isSynced = true
        lastSync = .now
        persistClean()
      } catch {
        isSynced = false
        persistDirty()
        notice = "有 \(conflictCount) 处改动在别的设备上也改过，已保留本机版本"
      }
    } catch APIError.unauthorized {
      needsSignIn = true
      isSynced = false
      if !hasCache { phase = .login }
    } catch {
      isSynced = false
      persistDirty()
      notice = (error as? LocalizedError)?.errorDescription
    }
  }

  /// 回到前台 / 用户手动点同步时补推
  func flushIfDirty() async {
    guard dirty, !offline else { return }
    await push()
  }

  /* ---------- 落盘 ---------- */
  /// 干净态：payload 与 base 存成同一份，下次 409 才有合并依据
  private func persistClean() {
    let stamp = lastSync ?? .now
    do {
      try store.saveClean(rev: rev, payload: doc, shared: shared, at: stamp)
      snapshot = Snapshot(rev: rev, payload: doc, base: doc,
                          dirty: false, shared: shared, updatedAt: stamp)
      dirty = false
      hasCache = true
    } catch {
      /* 存不下不该拦着人记账：内存里那份还在，下次同步成功再落 */
      notice = "本地保存失败：\(error.localizedDescription)"
    }
  }

  /// 脏态：只换 payload，base 保持上一次已知的服务端那份
  private func persistDirty() {
    let snap = Snapshot(rev: rev, payload: doc, base: baseDoc ?? snapshot?.base,
                        dirty: true, shared: shared, updatedAt: .now)
    do {
      try store.save(snap)
      snapshot = snap
      dirty = true
      hasCache = true
    } catch {
      notice = "本地保存失败：\(error.localizedDescription)"
    }
  }

  /* ---------- 派生数据 ---------- */
  var trips: [TripView] {
    doc.trips.sorted { lhs, rhs in
      /* 进行中在最前，其次待出发（按出发日正序），已完成沉底（按出发日倒序） */
      let rank: (TripStatus) -> Int = { status in
        switch status {
        case .ongoing: return 0
        case .planned: return 1
        case .completed: return 2
        }
      }
      let l = rank(lhs.status), r = rank(rhs.status)
      if l != r { return l < r }
      if lhs.status == .completed { return lhs.start > rhs.start }
      return lhs.start < rhs.start
    }
  }

  func bills(for trip: TripView) -> [BillView] {
    doc.bills(forTrip: trip.id)
  }

  func settlement(for trip: TripView) -> SettlementResult {
    Settlement.settle(
      trip: trip,
      bills: bills(for: trip),
      rates: Currency.rates(doc.settings),
      baseCurrency: Currency.base(doc.settings)
    )
  }

  /* ---------- settings 派生 ---------- */
  var billCategories: [BillCategory] {
    BillCategory.resolve(doc.settings)
  }

  var baseCurrency: String {
    Currency.base(doc.settings)
  }

  var rates: [String: Double] {
    Currency.rates(doc.settings)
  }
}
