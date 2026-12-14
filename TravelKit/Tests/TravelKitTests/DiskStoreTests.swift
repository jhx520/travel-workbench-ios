import XCTest
@testable import TravelKit

/* ============================================================
 * 本地快照的测试
 *
 * 这里守的不是「能不能存下来」，而是几个一旦错就静默丢数据的点：
 *   · 脏状态写盘时 base 不能被本地 doc 顶掉（否则 409 合并失去依据）；
 *   · 原子写不能让半截 JSON 留在盘上；
 *   · 文件坏了要当「没有」处理，而不是每次都崩。
 * ============================================================ */

final class DiskStoreTests: XCTestCase {

  private var dir: URL!

  override func setUpWithError() throws {
    dir = FileManager.default.temporaryDirectory
      .appendingPathComponent("diskstore-test-\(UUID().uuidString)", isDirectory: true)
  }

  override func tearDownWithError() throws {
    if let dir { try? FileManager.default.removeItem(at: dir) }
  }

  private func doc(_ name: String) -> PayloadDocument {
    PayloadDocument.with(trips: [
      AnyJSON.object(["id": .string("t1"), "name": .string(name)])
    ])
  }

  func testEmptyDirectoryLoadsNil() {
    let store = DiskStore(directory: dir)
    XCTAssertNil(store.load())
    XCTAssertFalse(FileManager.default.fileExists(atPath: store.path))
  }

  func testSaveThenLoad() throws {
    let store = DiskStore(directory: dir)
    try store.saveClean(rev: 7, payload: doc("京都"), shared: true)

    let snap = try XCTUnwrap(store.load())
    XCTAssertEqual(snap.rev, 7)
    XCTAssertFalse(snap.dirty)
    XCTAssertTrue(snap.shared)
    XCTAssertEqual(snap.payload.trips.first?.name, "京都")
    XCTAssertEqual(snap.base?.trips.first?.name, "京都")
  }

  func testDirtyKeepsBaseUnchanged() throws {
    /* 离线记了一笔：本地 doc 变了，但 base 必须还是上次服务端那份。
       这条错了的话，恢复网络后的 409 合并会拿本地当基准，
       把别的设备的改动整段覆盖掉 —— 而且不会报任何错。 */
    let store = DiskStore(directory: dir)
    try store.saveClean(rev: 3, payload: doc("服务端版本"), shared: false)

    var local = try XCTUnwrap(store.load()).payload
    local.upsert(PayloadDocument.Collections.trips, id: "t2",
                 AnyJSON.object(["id": .string("t2"), "name": .string("本地新加的")]))

    let previous = store.load()
    try store.saveDirty(from: previous, rev: 3, payload: local, shared: false)

    let snap = try XCTUnwrap(store.load())
    XCTAssertTrue(snap.dirty)
    XCTAssertEqual(snap.payload.trips.count, 2)
    XCTAssertEqual(snap.base?.trips.count, 1, "base 不能被本地改动污染")
    XCTAssertEqual(snap.base?.trips.first?.name, "服务端版本")
  }

  func testDirtyWithoutBaseStaysNil() throws {
    let store = DiskStore(directory: dir)
    let local = doc("离线先记的")
    try store.saveDirty(from: nil, rev: 0, payload: local, shared: false)

    let snap = try XCTUnwrap(store.load())
    XCTAssertNil(snap.base, "从没连上过服务端时 base 就该是空")
    XCTAssertTrue(snap.dirty)
  }

  func testCorruptFileIsTreatedAsEmptyAndRemoved() throws {
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let url = dir.appendingPathComponent("snapshot.json")
    try Data("{ 这不是 JSON".utf8).write(to: url)

    let store = DiskStore(directory: dir)
    XCTAssertNil(store.load(), "坏文件当没有")
    XCTAssertFalse(FileManager.default.fileExists(atPath: store.path), "顺手删掉，别每次启动都失败")
  }

  func testOverwriteIsAtomicAndLeavesOneFile() throws {
    let store = DiskStore(directory: dir)
    try store.saveClean(rev: 1, payload: doc("一"), shared: false)
    try store.saveClean(rev: 2, payload: doc("二"), shared: false)

    let files = try FileManager.default.contentsOfDirectory(atPath: dir.path)
    XCTAssertEqual(files, ["snapshot.json"], "不该留下临时文件")

    let snap = try XCTUnwrap(store.load())
    XCTAssertEqual(snap.rev, 2)
    XCTAssertEqual(snap.payload.trips.first?.name, "二")
  }

  func testSurvivesPayloadWithUnknownFields() throws {
    /* 网页版塞进来的字段要原样往返：本地快照也不能「帮我瘦身」 */
    let raw = AnyJSON.object([
      "trips": .array([
        .object([
          "id": .string("t1"),
          "name": .string("京都"),
          "wx": .object(["color": .string("#abcdef")])
        ])
      ]),
      "bills": .array([]),
      "version": .number(3)
    ])
    let store = DiskStore(directory: dir)
    try store.saveClean(rev: 1, payload: PayloadDocument(root: raw.objectValue ?? [:]), shared: false)

    let snap = try XCTUnwrap(store.load())
    XCTAssertEqual(snap.payload.trips.first?.raw["wx"]?["color"]?.textValue, "#abcdef")
    XCTAssertEqual(snap.payload.version, 3)
  }

  func testRemove() throws {
    let store = DiskStore(directory: dir)
    try store.saveClean(rev: 1, payload: doc("x"), shared: false)
    store.remove()
    XCTAssertNil(store.load())
  }
}
