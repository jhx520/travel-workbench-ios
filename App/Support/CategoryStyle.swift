import SwiftUI
import TravelKit

/* ============================================================
 * 记账分类的视觉映射（符号 + 颜色）
 * 颜色仍来自 settings.budgetCats / 内置六类，不新增字段。
 * ============================================================ */
extension BillCategory {
  /// 分类符号：内置六类各有专名，自建分类给通用标签
  static func symbol(for name: String) -> String {
    switch name {
    case "交通": return "airplane"
    case "住宿": return "bed.double.fill"
    case "餐饮": return "fork.knife"
    case "门票": return "ticket.fill"
    case "购物": return "bag.fill"
    case "其他": return "ellipsis.circle.fill"
    default: return "tag.fill"
    }
  }
}
