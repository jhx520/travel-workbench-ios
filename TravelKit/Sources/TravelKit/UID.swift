import Foundation

/* ============================================================
 * UID —— 与服务端同一套约定：`<collection>_<base36 时间><随机>`
 *
 * 服务端只校验「id 非空、≤80 字符、同一集合内唯一」，
 * 不要求特定格式，所以这里只保证两件事：可读前缀 + 不撞。
 * 时间戳放前面，同一次同步里新建的几条在按 id 排序时也是先后有序的。
 * ============================================================ */
public enum UID {
  public static func next(_ prefix: String) -> String {
    let millis = Int(Date().timeIntervalSince1970 * 1000)
    let random = UInt32.random(in: 0..<0xFFFFFF)
    return prefix + "_" + String(millis, radix: 36) + String(random, radix: 36)
  }
}
