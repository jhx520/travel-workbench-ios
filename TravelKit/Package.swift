// swift-tools-version: 6.0
import PackageDescription

/* 跨平台核心包：不 import SwiftUI / UIKit，只依赖 Foundation。
   这样在 Windows 上装 swift.org 的工具链就能直接 `swift test`，
   不必等云构建就能验证结算算法、日期天数、三方合并这些最容易出错的部分。

   两个容易踩的点：
   · `.iOS(.v18)` 这类具名版本要求 PackageDescription 6.0，
     写成 tools 5.9 会报 "'v18' is unavailable"。
   · tools 6.0 默认切到 Swift 6 语言模式（严格并发检查），
     会把这个包里的 Foundation 类型判成不 Sendable。这里锁回 .v5，
     等真要上并发改造时再单独开，别让语言模式和业务逻辑一起动。 */
let package = Package(
  name: "TravelKit",
  platforms: [
    .iOS(.v18),
    .macOS(.v14)
  ],
  products: [
    .library(name: "TravelKit", targets: ["TravelKit"])
  ],
  targets: [
    .target(
      name: "TravelKit",
      path: "Sources/TravelKit"
    ),
    .testTarget(
      name: "TravelKitTests",
      dependencies: ["TravelKit"],
      path: "Tests/TravelKitTests"
    )
  ],
  swiftLanguageModes: [.v5]
)
