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

  /* ---------- 数据 ---------- */
  var doc = PayloadDocument()
  var rev = 0
  var shared = false

  /// 上一次已知的「服务端那份」，三方合并的 base
  private var baseDoc: PayloadDocument?

  init() {
    serverText = defaults.string(forKey: "serverURL") ?? ""
    username = defaults.string(forKey: "username") ?? ""
  }

  /* ---------- 启动 ---------- */
  func bootstrap() async {
    guard !serverText.isEmpty else {
      phase = .login
      return
    }
    do {
      try await api.setBase(serverText)
      _ = try? await api.health()
      try await refresh()
      phase = .ready
    } catch {
      /* 任何原因（401 / 连不上）都退到登录页，但地址和账户名留着 */
      notice = (error as? LocalizedError)?.errorDescription
      phase = .login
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
    do {
      try await api.setBase(serverText)
      try await api.login(username: username, password: password)
      defaults.set(serverText, forKey: "serverURL")
      defaults.set(username, forKey: "username")
      password = ""
      try await refresh()
      offline = false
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
    baseDoc = nil
    doc = PayloadDocument()
    rev = 0
    isSynced = false
    conflictCount = 0
    phase = .login
  }

  /* ---------- 同步 ---------- */
  func refresh() async throws {
    do {
      switch try await api.fetchData() {
      case .notModified:
        isSynced = true
        lastSync = .now
      case .fresh(let envelope):
        doc = envelope.payload
        baseDoc = envelope.payload
        rev = envelope.rev
        shared = envelope.shared
        isSynced = true
        lastSync = .now
        conflictCount = 0
      }
    } catch APIError.unauthorized {
      phase = .login
      throw APIError.unauthorized
    }
  }

  /// 推一次；遇到 409 先三方合并再重试一次
  func push() async {
    guard !offline else { return }
    busy = true
    defer { busy = false }
    do {
      rev = try await api.save(payload: doc, rev: rev)
      baseDoc = doc
      isSynced = true
      lastSync = .now
    } catch APIError.conflict(let remote) {
      let outcome = PayloadMerge.merge(base: baseDoc, local: doc, remote: remote.payload)
      doc = outcome.document
      rev = remote.rev
      conflictCount = outcome.conflicts.count
      /* 合并结果再推一次；还冲突就停下来，让用户看到提示 */
      do {
        rev = try await api.save(payload: doc, rev: rev)
        baseDoc = doc
        isSynced = true
        lastSync = .now
      } catch {
        isSynced = false
        notice = "有 \(conflictCount) 处改动在别的设备上也改过，已保留本机版本"
      }
    } catch APIError.unauthorized {
      phase = .login
    } catch {
      isSynced = false
      notice = (error as? LocalizedError)?.errorDescription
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
