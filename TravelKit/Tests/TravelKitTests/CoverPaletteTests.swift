import XCTest
@testable import TravelKit

final class CoverPaletteTests: XCTestCase {
  func testSameInputSameIndex() {
    XCTAssertEqual(CoverPalette.index(for: "日本 · 东京大阪"), CoverPalette.index(for: "日本 · 东京大阪"))
    XCTAssertEqual(CoverPalette.index(for: "Swiss Trip"), CoverPalette.index(for: "Swiss Trip"))
  }

  func testIndexWithinRange() {
    let samples = ["", "a", "日本", "Swiss Trip", "2026 春 欧洲四国", "  京都  "]
    for s in samples {
      let i = CoverPalette.index(for: s)
      XCTAssertTrue((0..<CoverPalette.count).contains(i), "index out of range for \(s)")
    }
  }

  func testEmptyNameFallsBackToId() {
    XCTAssertEqual(CoverPalette.index(for: "", id: "trip-123"), CoverPalette.index(for: "trip-123"))
    XCTAssertEqual(CoverPalette.index(for: "   ", id: "trip-123"), CoverPalette.index(for: "trip-123"))
  }

  func testEmptyEverythingDoesNotCrash() {
    XCTAssertEqual(CoverPalette.index(for: ""), 0)
  }

  func testDifferentNamesSpreadAcrossPalette() {
    var seen = Set<Int>()
    for i in 0..<40 {
      seen.insert(CoverPalette.index(for: "行程 \(i)"))
    }
    XCTAssertGreaterThan(seen.count, 1, "hash should not collapse every name to one bucket")
  }
}
