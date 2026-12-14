// swift-tools-version: 5.9
import PackageDescription

/* 跨平台核心包：不 import SwiftUI / UIKit，只依赖 Foundation。
   这样在 Windows 上装 swift.org 的工具链就能直接 `swift test`，
   不必等云构建就能验证结算算法、日期天数、三方合并这些最容易出错的部分。 */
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
  swiftLanguageVersions: [.v5]
)
