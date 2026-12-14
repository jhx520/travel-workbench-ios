import Foundation

/* ============================================================
 * PayloadMerge —— 三方合并（base / local / remote）
 *
 * 服务端已经有乐观锁：PUT 带上 rev，不一致回 409 + 当前 payload。
 * 但「回 409 然后让人手动二选一」在手机上是很差的体验 ——
 * 真实场景多半是：手机上改了 A 行程，网页端同时改了 B 行程。
 *
 * 所以这里按「集合 + id」做三方合并：
 *   · 只有一边改动 -> 采用改动的那边；
 *   · 两边都改且结果相同 -> 采用（不算冲突）；
 *   · 两边都改且不同 -> 保留本地，并记一条冲突让 UI 提示。
 * 合并完再按新 rev 重推一次，绝大多数并发都会在这一步自然收敛。
 * ============================================================ */
public struct MergeConflict: Equatable, Sendable {
  public enum Resolution: String, Sendable {
    case localKept
    case remoteKept
  }

  public var collection: String
  public var itemId: String
  public var resolution: Resolution
}

public struct MergeOutcome: Equatable, Sendable {
  public var document: PayloadDocument
  public var conflicts: [MergeConflict]

  public var hasConflicts: Bool { !conflicts.isEmpty }
}

public enum PayloadMerge {

  public static func merge(
    base: PayloadDocument?,
    local: PayloadDocument,
    remote: PayloadDocument
  ) -> MergeOutcome {
    var out = PayloadDocument()
    var conflicts: [MergeConflict] = []

    for key in PayloadDocument.Collections.all {
      let (items, found) = mergeCollection(
        key,
        base: base?.items(key),
        local: local.items(key),
        remote: remote.items(key)
      )
      out.setItems(key, items)
      conflicts.append(contentsOf: found)
    }

    out.settings = mergeSettings(base: base?.settings, local: local.settings, remote: remote.settings)
    out.version = local.version != (base?.version ?? 3) ? local.version : remote.version
    out.normalize()
    return MergeOutcome(document: out, conflicts: conflicts)
  }

  /* ---------- 单集合合并 ---------- */
  private static func mergeCollection(
    _ name: String,
    base: [AnyJSON]?,
    local: [AnyJSON],
    remote: [AnyJSON]
  ) -> ([AnyJSON], [MergeConflict]) {
    let baseMap = index(base ?? [])
    let localMap = index(local)
    let remoteMap = index(remote)

    var conflicts: [MergeConflict] = []
    var result: [AnyJSON] = []
    var handled = Set<String>()

    /* 先按本地顺序走一遍，保持用户看到的排序不被打乱 */
    for item in local {
      guard let id = item["id"]?.textValue, !id.isEmpty else {
        result.append(item)
        continue
      }
      handled.insert(id)
      switch resolve(name, id, base: baseMap[id], local: localMap[id], remote: remoteMap[id]) {
      case .keep(let value, let conflict):
        if let v = value { result.append(v) }
        if let c = conflict { conflicts.append(c) }
      }
    }

    /* 再补上只有服务端才有的条目（别的设备新建的） */
    for item in remote {
      guard let id = item["id"]?.textValue, !id.isEmpty else { continue }
      if handled.contains(id) { continue }
      switch resolve(name, id, base: baseMap[id], local: nil, remote: remoteMap[id]) {
      case .keep(let value, let conflict):
        if let v = value { result.append(v) }
        if let c = conflict { conflicts.append(c) }
      }
    }

    return (result, conflicts)
  }

  private enum Decision {
    case keep(AnyJSON?, MergeConflict?)
  }

  private static func resolve(
    _ collection: String,
    _ id: String,
    base: AnyJSON?,
    local: AnyJSON?,
    remote: AnyJSON?
  ) -> Decision {
    let localChanged = !equals(local, base)
    let remoteChanged = !equals(remote, base)

    if !localChanged && !remoteChanged {
      return .keep(local ?? remote, nil)
    }
    if localChanged && !remoteChanged {
      return .keep(local, nil)      // 本地删了就是 nil（等于删除）
    }
    if !localChanged && remoteChanged {
      return .keep(remote, nil)
    }
    if equals(local, remote) {
      return .keep(local, nil)
    }
    /* 两边都改且不同：本地优先，记冲突 */
    return .keep(local ?? remote, MergeConflict(collection: collection, itemId: id, resolution: .localKept))
  }

  /* ---------- settings 浅合并 ---------- */
  private static func mergeSettings(
    base: [String: AnyJSON]?,
    local: [String: AnyJSON],
    remote: [String: AnyJSON]
  ) -> [String: AnyJSON] {
    let baseMap = base ?? [:]
    var out = remote
    let keys = Set(local.keys).union(remote.keys)
    for key in keys {
      let localChanged = !equals(local[key], baseMap[key])
      let remoteChanged = !equals(remote[key], baseMap[key])
      if localChanged && !remoteChanged {
        if let v = local[key] { out[key] = v } else { out.removeValue(forKey: key) }
      } else if !localChanged && remoteChanged {
        if let v = remote[key] { out[key] = v } else { out.removeValue(forKey: key) }
      } else if localChanged && remoteChanged {
        if let v = local[key] { out[key] = v }
      }
    }
    return out
  }

  private static func index(_ items: [AnyJSON]) -> [String: AnyJSON] {
    var map: [String: AnyJSON] = [:]
    for item in items {
      if let id = item["id"]?.textValue, !id.isEmpty {
        map[id] = item
      }
    }
    return map
  }

  private static func equals(_ a: AnyJSON?, _ b: AnyJSON?) -> Bool {
    switch (a, b) {
    case (nil, nil): return true
    case (nil, .some(let x)), (.some(let x), nil): return x.isNull
    default: return a == b
    }
  }
}
