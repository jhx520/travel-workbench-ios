import Foundation

/* ============================================================
 * PackingItem —— 打包清单条目
 *
 * 字段与网页版一致：{ id, name, cat, done, tripId }
 *   · cat 固定四个：doc 证件必备 / clothes 衣物 / elec 电子设备 / life 生活用品
 *   · tripId 为空表示「全局清单」，不挂在某一趟行程上
 * ============================================================ */
public struct PackingItem: Identifiable, Equatable, Sendable {
  public var raw: AnyJSON

  public init(raw: AnyJSON) { self.raw = raw }

  public var id: String { raw["id"]?.textValue ?? "" }
  public var name: String { raw["name"]?.textValue ?? "" }
  public var cat: String {
    let c = raw["cat"]?.textValue ?? ""
    return c.isEmpty ? "life" : c
  }
  public var done: Bool { raw["done"]?.boolValue ?? false }
  public var tripId: String { raw["tripId"]?.textValue ?? "" }

  /// 勾选 / 取消：只改 done 一个键，其余字段原样保留
  public func toggled() -> AnyJSON {
    raw.setting("done", .bool(!done))
  }

  public var json: AnyJSON {
    AnyJSON.make([
      ("id", .string(id)),
      ("name", .string(name)),
      ("cat", .string(cat)),
      ("done", .bool(done)),
      ("tripId", .string(tripId))
    ])
  }
}

/* 四个内置分类：键 + 中文名。颜色属于界面，放在 App 的 Theme 里。 */
public struct PackCategory: Identifiable, Equatable, Sendable {
  public var id: String
  public var name: String

  public init(id: String, name: String) {
    self.id = id
    self.name = name
  }

  public static let all: [PackCategory] = [
    PackCategory(id: "doc", name: "证件必备"),
    PackCategory(id: "clothes", name: "衣物"),
    PackCategory(id: "elec", name: "电子设备"),
    PackCategory(id: "life", name: "生活用品")
  ]

  public static func name(of key: String) -> String {
    all.first { $0.id == key }?.name ?? "生活用品"
  }
}
