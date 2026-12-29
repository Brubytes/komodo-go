import Foundation

enum KomodoError: Error, Equatable {
  /// No answer: offline, VPN off, server down.
  case unreachable
  /// The API key is wrong or may not do this.
  case denied
  case failed(String)
}

/// Komodo's RPC-style API: `POST /read` or `/execute` with `{type, params}`.
struct KomodoClient {
  let credentials: WidgetCredentials
  var timeout: TimeInterval = 12

  func read(_ type: String, _ params: [String: Any] = [:]) async throws -> JSON {
    try await call("read", type, params)
  }

  func execute(_ type: String, _ params: [String: Any]) async throws -> JSON {
    try await call("execute", type, params)
  }

  private func call(_ module: String, _ type: String, _ params: [String: Any]) async throws -> JSON {
    guard let url = Self.url(credentials.baseUrl, module) else { throw KomodoError.unreachable }
    var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
    request.httpMethod = "POST"
    for (key, value) in credentials.headers { request.setValue(value, forHTTPHeaderField: key) }
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: ["type": type, "params": params])

    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await Self.session.data(for: request)
    } catch {
      throw KomodoError.unreachable
    }
    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
    switch status {
    case 200..<300:
      do { return try JSON(data: data) } catch { throw KomodoError.failed("Unexpected answer") }
    case 401, 403: throw KomodoError.denied
    case 502, 503, 504: throw KomodoError.unreachable
    default:
      let message = (try? JSON(data: data))?["error"].text
      throw KomodoError.failed(message ?? "HTTP \(status)")
    }
  }

  /// Without a scheme the app assumes HTTPS (`normalizeTransportBaseUrl`).
  static func url(_ baseUrl: String, _ module: String) -> URL? {
    var base = baseUrl.trimmingCharacters(in: .whitespacesAndNewlines)
    if base.isEmpty { return nil }
    if !base.hasPrefix("http://"), !base.hasPrefix("https://") { base = "https://\(base)" }
    while base.hasSuffix("/") { base.removeLast() }
    return URL(string: "\(base)/\(module)")
  }

  /// Never follows redirects: they would carry the API key to another host.
  private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(
      _ session: URLSession, task: URLSessionTask,
      willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest
    ) async -> URLRequest? { nil }
  }

  private static let session: URLSession = {
    let config = URLSessionConfiguration.ephemeral
    config.waitsForConnectivity = false
    return URLSession(configuration: config, delegate: NoRedirects(), delegateQueue: nil)
  }()
}
