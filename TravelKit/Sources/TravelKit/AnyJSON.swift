import Foundation

/* ============================================================
 * AnyJSON —— 无损 JSON 树
 *
 * 为什么不用 Codable 结构体直接映射 Trip / Bill：
 * 服务端存的是「整份 payload」，网页版往里塞了很多客户端字段
 * （trip.wx、trip.coverIdx、bill.__masked、spot.notes…）。
 * 如果 iOS 端把它们解码成固定字段的结构体，再 encode 回去 PUT，
 * 没被结构体声明的字段会**整批消失** —— 一次保存就静默删数据，
 * 而且网页端刷出来才发现，很难归因。
 *
 * 所以模型层留成 JSON 树，只有「要读要改的那几个字段」用视图包一层，
 * 写回时只覆盖那一个键，其余原样带回去。
 * ============================================================ */
public enum AnyJSON: Codable, Equatable, Sendable {
  case null
  case bool(Bool)
  case number(Double)
  case string(String)
  case array([AnyJSON])
  case object([String: AnyJSON])

  public init(from decoder: Decoder) throws {
    let c = try decoder.singleValueContainer()
    if c.decodeNil() {
      self = .null
      return
    }
    /* 顺序有讲究：先试 Double 再试 Bool。
       如果反过来，Foundation 会把数字 1 解成 true，
       于是 `share: 1` 这种老数据会变成布尔，写回去语义就变了。 */
    if let d = try? c.decode(Double.self) {
      self = .number(d)
      return
    }
    if let s = try? c.decode(String.self) {
      self = .string(s)
      return
    }
    if let b = try? c.decode(Bool.self) {
      self = .bool(b)
      return
    }
    if let a = try? c.decode([AnyJSON].self) {
      self = .array(a)
      return
    }
    if let o = try? c.decode([String: AnyJSON].self) {
      self = .object(o)
      return
    }
    throw DecodingError.dataCorruptedError(in: c, debugDescription: "无法识别的 JSON 值")
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.singleValueContainer()
    switch self {
    case .null: try c.encodeNil()
    case .bool(let v): try c.encode(v)
    case .number(let v):
      /* 整数值按整数写出去：1.0 -> 1，省得网页端 diff 里全是无意义的小数点 */
      if v == v.rounded(), abs(v) < 9e15 {
        try c.encode(Int(v))
      } else {
        try c.encode(v)
      }
    case .string(let v): try c.encode(v)
    case .array(let v): try c.encode(v)
    case .object(let v): try c.encode(v)
    }
  }
}

/* ---------- 取值 ---------- */
public extension AnyJSON {
  subscript(key: String) -> AnyJSON? {
    if case .object(let o) = self { return o[key] }
    return nil
  }

  var stringValue: String? {
    if case .string(let s) = self { return s }
    return nil
  }

  /// 数字或数字字符串都当文本读：id 有历史数据写成数字的情况
  var textValue: String? {
    switch self {
    case .string(let s): return s
    case .number(let d):
      if d == d.rounded(), abs(d) < 9e15 { return String(Int(d)) }
      return String(d)
    default: return nil
    }
  }

  var doubleValue: Double? {
    switch self {
    case .number(let d): return d
    case .string(let s): return Double(s)
    default: return nil
    }
  }

  var intValue: Int? {
    guard let d = doubleValue else { return nil }
    return Int(d.rounded())
  }

  var boolValue: Bool? {
    switch self {
    case .bool(let b): return b
    case .number(let d): return d != 0
    default: return nil
    }
  }

  var arrayValue: [AnyJSON]? {
    if case .array(let a) = self { return a }
    return nil
  }

  var objectValue: [String: AnyJSON]? {
    if case .object(let o) = self { return o }
    return nil
  }

  var isNull: Bool {
    if case .null = self { return true }
    return false
  }

  /* 空字符串 / 空数组 / 缺失，统一当「没填」 */
  var isEmptyValue: Bool {
    switch self {
    case .null: return true
    case .string(let s): return s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    case .array(let a): return a.isEmpty
    case .object(let o): return o.isEmpty
    default: return false
    }
  }
}

/* ---------- 构造与修改 ---------- */
public extension AnyJSON {
  static func string(orEmpty value: String?) -> AnyJSON {
    guard let v = value, !v.isEmpty else { return .string("") }
    return .string(v)
  }

  static func number(orZero value: Double?) -> AnyJSON {
    .number(value ?? 0)
  }

  /// 只在对象上生效：把某个键设成新值，其余键原样保留
  func setting(_ key: String, _ value: AnyJSON) -> AnyJSON {
    var o = objectValue ?? [:]
    o[key] = value
    return .object(o)
  }

  func removing(_ key: String) -> AnyJSON {
    var o = objectValue ?? [:]
    o.removeValue(forKey: key)
    return .object(o)
  }
}

/* ---------- 便捷构造 ---------- */
public extension AnyJSON {
  static func make(_ pairs: [(String, AnyJSON)]) -> AnyJSON {
    var o: [String: AnyJSON] = [:]
    for (k, v) in pairs { o[k] = v }
    return .object(o)
  }
}
