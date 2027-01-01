import Cocoa
import CryptoKit

/// Messages to support. The only network use in the app, and only after the person presses Send.
/// The service is github.com/longroadsoftware/mediaflow-report-relay: each Mac asks once for a key of its own, then signs with it.
/// Builds without an enrolment key in Info.plist (any build from source) offer email instead.
enum Support {
  static let address = "https://support-relay.checkandroll.app", email = "support@longroadsoftware.com", product = "Brimlook"
  static let kinds: [String: String] = ["help": "Question", "feature": "Idea or feedback", "problem": "Problem"]
  static let longest = 20_000
  static let service = "com.longroadsoftware.print-viewer.relay"
  struct Own: Codable { var install: String, id: String?, key: String? }

  static var enrolmentKey: String? {
    #if SELFTEST
    return String(repeating: "t", count: 64)
    #else
    let k = Bundle.main.object(forInfoDictionaryKey: "BLRelayEnrolmentKey") as? String ?? ""
    return k.count >= 32 ? k : nil
    #endif
  }

  /// Everything the app adds to the person's own words. Nothing about files, folders or the Mac's name.
  static var details: String {
    let i = Bundle.main.infoDictionary ?? [:], v = ProcessInfo.processInfo.operatingSystemVersion
    #if arch(arm64)
    let chip = "Apple silicon"
    #else
    let chip = "Intel"
    #endif
    return "App: \(product) \(i["CFBundleShortVersionString"] ?? "?") (\(i["CFBundleVersion"] ?? "?"))\nmacOS: \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)\nMac: \(chip)"
  }

  /// The message's fields, checked. Throws words for the person.
  static func message(kind: String, text: String, reply: String) throws -> [String: String] {
    let text = text.trimmingCharacters(in: .whitespacesAndNewlines), reply = reply.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let label = kinds[kind] else { throw Fail(text: "Choose what this is about.") }
    guard !text.isEmpty else { throw Fail(text: "Write a message first.") }
    guard text.count <= longest else { throw Fail(text: "That message is too long. Shorten it and try again.") }
    guard reply.isEmpty || (reply.count <= 254 && reply.range(of: #"^[^\s@<>,"]+@[^\s@<>,"]+\.[^\s@<>,"]+$"#, options: .regularExpression) != nil) else { throw Fail(text: "Check the email address, or leave it empty.") }
    let first = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? label
    var m = ["kind": kind, "title": String(first.prefix(100)), "body": text + "\n\n---\n" + details, "product": product, "signature": ""]
    if !reply.isEmpty { m["reply_to"] = reply }
    return m
  }

  static func mailto(kind: String, text: String) -> URL? {
    var c = URLComponents(); c.scheme = "mailto"; c.path = email
    c.queryItems = [URLQueryItem(name: "subject", value: "\(product): \(kinds[kind] ?? "Question")"), URLQueryItem(name: "body", value: text + "\n\n---\n" + details)]
    c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
    return c.url
  }

  static func signed(_ path: String, _ fields: [String: String], key: String, id: String? = nil) throws -> URLRequest {
    let body = try JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys]), stamp = String(Int(Date().timeIntervalSince1970))
    let mac = HMAC<SHA256>.authenticationCode(for: Data((stamp + ".").utf8) + body, using: SymmetricKey(data: Data(key.utf8)))
    var r = URLRequest(url: URL(string: address + "/" + path)!, timeoutInterval: 30)
    r.httpMethod = "POST"; r.httpBody = body
    r.setValue("application/json", forHTTPHeaderField: "Content-Type")
    r.setValue(stamp, forHTTPHeaderField: "X-Report-Timestamp")
    r.setValue(mac.map { String(format: "%02x", $0) }.joined(), forHTTPHeaderField: "X-Report-Signature")
    if let id { r.setValue(id, forHTTPHeaderField: "X-Report-Key") }
    return r
  }

  /// Sends one message and returns its reference, such as R-12. Asks for a new key once if the service does not know this Mac's.
  static func send(_ message: [String: String]) async throws -> String {
    guard let enrolmentKey else { throw Fail(text: "This copy cannot send messages. Use Email instead.") }
    func ask(_ r: URLRequest) async throws -> (Int, [String: Any]) {
      do {
        let (data, status) = try await transport(r)
        return (status, (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:])
      } catch { throw Fail(text: "Could not reach support. Check your connection and try again, or use Email instead.") }
    }
    func refusal(_ status: Int) -> Fail {
      Fail(text: status == 429 ? "Too many messages just now. Try again later, or use Email instead." : "Support did not take the message. Use Email instead.")
    }
    func enrol(_ install: String) async throws -> Own {
      let (status, a) = try await ask(signed("enrol", ["install": install], key: enrolmentKey))
      guard status == 201 || status == 200, let id = a["key_id"] as? String, let key = a["key"] as? String, key.count == 64 else { throw refusal(status) }
      let own = Own(install: install, id: id, key: key); store.keep(own); return own
    }
    let held = store.read(), install = held?.install ?? UUID().uuidString
    var own: Own
    if let held, held.id != nil, held.key != nil { own = held } else { own = try await enrol(install) }
    for again in [true, false] {
      var fields = message; fields["install"] = own.install
      let (status, a) = try await ask(signed("report", fields, key: own.key!, id: own.id))
      if status == 202 { return "" }
      if status == 200 || status == 201, a["issue"] is Int { return a["reference"] as? String ?? "" }
      guard again, status == 401, a["revoked"] as? Bool != true else { throw refusal(status) }
      own = try await enrol(own.install)
    }
    throw refusal(0)
  }

  // This Mac's own key: in the Keychain, and in memory if the Keychain will not keep it.
  final class Store {
    private var memory: Own?
    private let item: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: Support.service, kSecAttrAccount as String: "ownKey"]
    func read() -> Own? {
      if let memory { return memory }
      #if SELFTEST
      return nil
      #else
      var out: AnyObject?
      guard SecItemCopyMatching(item.merging([kSecReturnData as String: true]) { a, _ in a } as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
      return try? JSONDecoder().decode(Own.self, from: data)
      #endif
    }
    func keep(_ own: Own) {
      memory = own
      #if !SELFTEST
      guard let data = try? JSONEncoder().encode(own) else { return }
      if SecItemUpdate(item as CFDictionary, [kSecValueData as String: data] as CFDictionary) == errSecItemNotFound {
        SecItemAdd(item.merging([kSecValueData as String: data]) { a, _ in a } as CFDictionary, nil)
      }
      #endif
    }
  }
  static let store = Store()

  #if SELFTEST
  /// Stands in for the service: gives a key, does not know it the first time, then takes the message.
  static var requests: [[String: Any]] = [], agree = false
  static func transport(_ r: URLRequest) async throws -> (Data, Int) {
    let path = r.url!.lastPathComponent
    requests.append(["path": path, "body": String(decoding: r.httpBody ?? Data(), as: UTF8.self), "headers": r.allHTTPHeaderFields ?? [:]])
    if path == "enrol" { return (Data("{\"key_id\":\"0123456789abcdef\",\"key\":\"\(String(repeating: "a", count: 64))\"}".utf8), 201) }
    return requests.filter { $0["path"] as? String == "report" }.count == 1 ? (Data("{\"unknown\":true}".utf8), 401) : (Data("{\"issue\":12,\"reference\":\"R-12\"}".utf8), 201)
  }
  #else
  static func transport(_ r: URLRequest) async throws -> (Data, Int) {
    let (data, response) = try await URLSession(configuration: .ephemeral).data(for: r)
    return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
  }
  #endif

  /// Asks once, before the first message ever sent. Called on the main thread.
  static func consent(_ window: NSWindow, _ then: @escaping (Bool) -> Void) {
    #if SELFTEST
    then(agree)
    #else
    if UserDefaults.standard.bool(forKey: "supportAllowed") { return then(true) }
    let a = NSAlert(); a.messageText = "Send this to Brimlook support?"
    a.informativeText = "Your message goes over the internet to Long Road Software, who make Brimlook. It holds what you wrote, your email address if you gave one, the app and macOS versions, the type of Mac, and a random number that stands for this copy. Brimlook asks only this once, and sends only when you press Send."
    a.addButton(withTitle: "Send"); a.addButton(withTitle: "Cancel")
    a.beginSheetModal(for: window) { let ok = $0 == .alertFirstButtonReturn; if ok { UserDefaults.standard.set(true, forKey: "supportAllowed") }; then(ok) }
    #endif
  }
}
