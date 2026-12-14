import Foundation
import TravelKit

/* ============================================================
 * APIClient —— 对接现有网页版后端
 *
 * 三个必须接住的行为（都是后端已有的，客户端别自己发明）：
 *   1. 登录是 HttpOnly Cookie `td_sid`，7 天固定过期、不滑动续期。
 *      所以不要自己存 token，交给 HTTPCookieStorage；过期就是 401，
 *      统一回登录页，别试图偷偷续。
 *   2. GET /api/data 支持 ETag + If-None-Match，内容没变回 304。
 *      弱网下省掉 22KB 的往返，必须用上。
 *   3. PUT /api/data 带 rev 做乐观锁，不一致回 409 + 当前 payload。
 *      收到 409 不是报错，是「该合并了」。
 * ============================================================ */

struct DataEnvelope: Sendable {
  var rev: Int
  var updatedAt: String
  var datasetId: String
  var shared: Bool
  var payload: PayloadDocument
}

enum APIError: LocalizedError {
  case badURL
  case unauthorized
  case conflict(DataEnvelope)
  case http(Int, String)
  case transport(String)

  var errorDescription: String? {
    switch self {
    case .badURL:
      return "服务器地址填得不对，例如 https://travel.example.com"
    case .unauthorized:
      return "登录已过期，请重新登录"
    case .conflict:
      return "数据已被其他设备更新，正在合并"
    case .http(_, let message):
      return message
    case .transport(let message):
      return "连不上服务器：\(message)"
    }
  }
}

actor APIClient {
  private var baseURL: URL?
  private var lastETag: String?
  private let session: URLSession

  init() {
    let config = URLSessionConfiguration.default
    /* 8 秒硬闸：弱网下宁可退回来重试，也别让人对着转圈猜 */
    config.timeoutIntervalForRequest = 8
    config.timeoutIntervalForResource = 20
    config.httpCookieStorage = HTTPCookieStorage.shared
    config.httpShouldSetCookies = true
    config.waitsForConnectivity = false
    session = URLSession(configuration: config)
  }

  /* ---------- 地址 ---------- */
  func setBase(_ raw: String) throws {
    var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if text.isEmpty { throw APIError.badURL }
    if !text.lowercased().hasPrefix("http://") && !text.lowercased().hasPrefix("https://") {
      text = "http://" + text
    }
    guard let url = URL(string: text), let host = url.host, !host.isEmpty else {
      throw APIError.badURL
    }
    baseURL = url
  }

  private func url(_ path: String) throws -> URL {
    guard let base = baseURL else { throw APIError.badURL }
    var root = base.absoluteString
    while root.hasSuffix("/") { root.removeLast() }
    guard let full = URL(string: root + path) else { throw APIError.badURL }
    return full
  }

  /* ---------- 健康检查 ---------- */
  func health() async throws -> String {
    let (data, http) = try await send(path: "/api/health", method: "GET")
    try validate(data, http)
    struct Health: Decodable { let ok: Bool?; let version: String? }
    let h = try? JSONDecoder().decode(Health.self, from: data)
    return h?.version ?? "未知"
  }

  /* ---------- 登录 ---------- */
  func login(username: String, password: String) async throws {
    let body = try JSONEncoder().encode(["username": username, "password": password])
    let (data, http) = try await send(path: "/api/auth/login", method: "POST", body: body)
    try validate(data, http)
  }

  func logout() async {
    _ = try? await send(path: "/api/auth/logout", method: "POST")
    lastETag = nil
  }

  /* ---------- 读数据 ---------- */
  enum FetchResult: Sendable {
    case notModified
    case fresh(DataEnvelope)
  }

  func fetchData() async throws -> FetchResult {
    let (data, http) = try await send(path: "/api/data", method: "GET", ifNoneMatch: lastETag)
    if http.statusCode == 304 { return .notModified }
    try validate(data, http)
    let dto = try decodeEnvelope(data)
    lastETag = http.value(forHTTPHeaderField: "ETag")
    return .fresh(dto)
  }

  /* ---------- 写数据 ---------- */
  private struct SaveBody: Encodable {
    let payload: PayloadDocument
    let rev: Int
  }

  private struct SaveResult: Decodable {
    let ok: Bool?
    let rev: Int
  }

  func save(payload: PayloadDocument, rev: Int) async throws -> Int {
    let body = try JSONEncoder().encode(SaveBody(payload: payload, rev: rev))
    let (data, http) = try await send(path: "/api/data", method: "PUT", body: body)
    if http.statusCode == 409 {
      let envelope = try decodeEnvelope(data)
      throw APIError.conflict(envelope)
    }
    try validate(data, http)
    lastETag = nil
    let r = try JSONDecoder().decode(SaveResult.self, from: data)
    return r.rev
  }

  /* ---------- 底层 ---------- */
  private func send(
    path: String,
    method: String = "GET",
    body: Data? = nil,
    ifNoneMatch: String? = nil
  ) async throws -> (Data, HTTPURLResponse) {
    var req = URLRequest(url: try url(path))
    req.httpMethod = method
    req.setValue("application/json", forHTTPHeaderField: "Accept")
    if let body {
      req.httpBody = body
      req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    }
    if let ifNoneMatch {
      req.setValue(ifNoneMatch, forHTTPHeaderField: "If-None-Match")
    }
    do {
      let (data, response) = try await session.data(for: req)
      guard let http = response as? HTTPURLResponse else {
        throw APIError.transport("响应格式异常")
      }
      return (data, http)
    } catch let e as APIError {
      throw e
    } catch {
      throw APIError.transport(error.localizedDescription)
    }
  }

  private struct ErrorBody: Decodable { let error: String? }

  private func validate(_ data: Data, _ http: HTTPURLResponse) throws {
    let code = http.statusCode
    if (200..<300).contains(code) { return }
    if code == 401 { throw APIError.unauthorized }
    let message = (try? JSONDecoder().decode(ErrorBody.self, from: data))?.error
    throw APIError.http(code, message ?? "请求失败（\(code)）")
  }

  private struct DataDTO: Decodable {
    let rev: Int
    let updatedAt: String?
    let datasetId: String?
    let shared: Bool?
    let payload: PayloadDocument
  }

  private func decodeEnvelope(_ data: Data) throws -> DataEnvelope {
    let dto = try JSONDecoder().decode(DataDTO.self, from: data)
    return DataEnvelope(
      rev: dto.rev,
      updatedAt: dto.updatedAt ?? "",
      datasetId: dto.datasetId ?? "",
      shared: dto.shared ?? false,
      payload: dto.payload
    )
  }
}
