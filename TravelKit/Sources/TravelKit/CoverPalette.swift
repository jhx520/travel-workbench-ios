import Foundation

/* 封面兜底配色索引。
   与网页版 site/js/store.js 的 phCover 同一套公式：
     k = (k * 31 + charCode) % 9973 → 取 k % 色对数
   同名（空则用 id）永远落在同一组，不会刷新一次换一张脸。
   纯逻辑放 TravelKit，方便在 Windows 上直接单测。 */
public enum CoverPalette {
  public static let count = 8

  public static func index(for name: String, id: String = "") -> Int {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    let key = trimmed.isEmpty ? id : trimmed
    var k = 0
    for unit in key.utf16 {
      k = (k * 31 + Int(unit)) % 9973
    }
    return k % count
  }
}
