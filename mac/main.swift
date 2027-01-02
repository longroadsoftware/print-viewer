import Cocoa
import WebKit
import UniformTypeIdentifiers

let kinds: Set<String> = ["3mf", "stl", "gcode"]
let saveFolder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads/3D prints", isDirectory: true)
struct Fail: LocalizedError { let text: String; var errorDescription: String? { text } }

/// Turns a path from the page into a real one.
func resolve(_ path: String) -> URL { URL(fileURLWithPath: (path as NSString).expandingTildeInPath).standardizedFileURL.resolvingSymlinksInPath() }
/// The page may read or open only 3MF, STL and G-code files.
func printFile(_ path: String) throws -> URL {
  let url = resolve(path)
  guard kinds.contains(url.pathExtension.lowercased()) else { throw Fail(text: "Only 3MF, STL and G-code files can be opened.") }
  return url
}

/// What the page gets back from the folder picker. `path` is typed on purpose: `url.path : NSNull()` picks URL's path() method, which cannot be sent to the page.
func picked(_ url: URL?) -> Any { guard let path: String = url?.path else { return NSNull() }; return path }
/// Words for the page. EPERM marks a permission problem, as it does in the Claude app.
func explain(_ error: Error) -> String {
  let e = error as NSError
  // A file that is only a cloud placeholder can fail in several ways when its cloud app cannot download it.
  let under = e.userInfo[NSUnderlyingErrorKey] as? NSError ?? e
  let path = e.userInfo[NSFilePathErrorKey] as? String ?? (e.userInfo[NSURLErrorKey] as? URL)?.path
  if (under.domain == NSPOSIXErrorDomain && under.code == Int(EDEADLK)) || path.map(onlineOnly) == true {
    return "This file is stored online, and its contents are not on this Mac. Open the app it is stored with, such as OneDrive, sign in, and try again. If you no longer have that app, download the file from its website."
  }
  guard e.domain == NSCocoaErrorDomain else { return e.localizedDescription }
  switch e.code {
  case NSFileReadNoPermissionError, NSFileWriteNoPermissionError: return "EPERM: " + e.localizedDescription
  case NSFileReadNoSuchFileError, NSFileNoSuchFileError: return "It is no longer there. It may have been moved, renamed or deleted."
  default: return e.localizedDescription
  }
}

final class App: NSObject, NSApplicationDelegate, WKURLSchemeHandler, WKScriptMessageHandlerWithReply, WKNavigationDelegate, WKUIDelegate {
  var window: NSWindow!, web: WKWebView!, waiting: [String] = [], ready = false, search: Search?, stopped = Set<ObjectIdentifier>()

  func applicationDidFinishLaunching(_ note: Notification) {
    buildMenu()
    let config = WKWebViewConfiguration()
    config.setURLSchemeHandler(self, forURLScheme: "printviewer")
    config.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "native")
    web = WKWebView(frame: .zero, configuration: config)
    web.navigationDelegate = self; web.uiDelegate = self
    window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 980, height: 860), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
    window.title = "Brimlook"; window.contentView = web; window.minSize = NSSize(width: 420, height: 520)
    window.center(); window.setFrameAutosaveName("main"); window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
    web.load(URLRequest(url: URL(string: "printviewer://app/index.html")!))
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { true }
  func application(_ app: NSApplication, open urls: [URL]) { waiting += urls.filter { $0.isFileURL }.map(\.path); flush() }
  func webView(_ w: WKWebView, didFinish n: WKNavigation!) { ready = true; flush() }
  func flush() {
    guard ready else { return }
    for path in waiting { web.callAsyncJavaScript("window.openDisk(path)", arguments: ["path": path], in: nil, in: .page) { _ in } }
    waiting = []
  }
  // The page never leaves the app; web links open in the browser.
  func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
    if a.request.url?.scheme == "printviewer" { return decisionHandler(.allow) }
    if a.navigationType == .linkActivated, let url = a.request.url, url.scheme == "https" { NSWorkspace.shared.open(url) }
    decisionHandler(.cancel)
  }
  func webView(_ w: WKWebView, runOpenPanelWith p: WKOpenPanelParameters, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
    let panel = NSOpenPanel(); panel.allowsMultipleSelection = p.allowsMultipleSelection
    panel.allowedContentTypes = kinds.compactMap { UTType(filenameExtension: $0) }
    panel.beginSheetModal(for: window) { completionHandler($0 == .OK ? panel.urls : nil) }
  }

  // Serves the page itself, and the bytes of a chosen print file.
  func webView(_ w: WKWebView, start task: WKURLSchemeTask) {
    let url = task.request.url!, id = ObjectIdentifier(task)
    DispatchQueue.global(qos: .userInitiated).async {
      let result = Result { () -> (Data, String) in
        if url.path == "/file", let path = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "path" })?.value {
          return (try Data(contentsOf: printFile(path)), "application/octet-stream")
        }
        guard url.path == "/index.html", let page = Bundle.main.url(forResource: "index", withExtension: "html") else { throw Fail(text: "Not found") }
        return (try Data(contentsOf: page), "text/html; charset=utf-8")
      }
      DispatchQueue.main.async {
        if self.stopped.remove(id) != nil { return }
        switch result {
        case .success(let (data, type)):
          task.didReceive(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": type, "Content-Length": "\(data.count)"])!)
          task.didReceive(data); task.didFinish()
        case .failure(let error):
          let text = Data(explain(error).utf8)
          task.didReceive(HTTPURLResponse(url: url, statusCode: 404, httpVersion: nil, headerFields: ["Content-Type": "text/plain; charset=utf-8", "Content-Length": "\(text.count)"])!)
          task.didReceive(text); task.didFinish()
        }
      }
    }
  }
  func webView(_ w: WKWebView, stop task: WKURLSchemeTask) { stopped.insert(ObjectIdentifier(task)) }

  // The few things the page can ask the Mac to do.
  func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage, replyHandler: @escaping (Any?, String?) -> Void) {
    guard m.frameInfo.isMainFrame, let q = m.body as? [String: Any], let op = q["op"] as? String else { return replyHandler(nil, "Bad request") }
    let path = q["path"] as? String ?? ""
    if op == "choose" {
      #if SELFTEST
      return replyHandler(picked(path.isEmpty ? nil : resolve(path)), nil)
      #else
      let panel = NSOpenPanel(); panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.prompt = "Browse"
      panel.directoryURL = resolve(path)
      return panel.beginSheetModal(for: window) { replyHandler(picked($0 == .OK ? panel.url : nil), nil) }
      #endif
    }
    if op == "launch" {
      do {
        let file = try printFile(path)
        guard let studio = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.bambulab.bambu-studio") else { throw Fail(text: "Bambu Studio is not installed on this Mac. Get it from bambulab.com, then try again.") }
        return NSWorkspace.shared.open([file], withApplicationAt: studio, configuration: NSWorkspace.OpenConfiguration()) { _, e in DispatchQueue.main.async { replyHandler(e == nil ? true : nil, e.map(explain)) } }
      } catch { return replyHandler(nil, explain(error)) }
    }
    switch op {
    case "reveal":
      do {
        let file = try printFile(path)
        guard FileManager.default.fileExists(atPath: file.path) else { throw CocoaError(.fileNoSuchFile) }
        #if !SELFTEST
        NSWorkspace.shared.activateFileViewerSelecting([file])
        #endif
        return replyHandler(true, nil)
      } catch { return replyHandler(nil, explain(error)) }
    case "found": return replyHandler(search?.news(from: Int(path) ?? 0) ?? NSNull(), nil)
    case "findstop": search?.stop(); return replyHandler(true, nil)
    case "support": return replyHandler(["send": Support.enrolmentKey != nil, "details": Support.details], nil)
    case "send", "email":
      let form = (try? JSONSerialization.jsonObject(with: Data((q["data"] as? String ?? "").utf8))) as? [String: String] ?? [:]
      if op == "email" {
        guard let url = Support.mailto(kind: path, text: form["text"] ?? ""), NSWorkspace.shared.open(url) else { return replyHandler(nil, "No mail app opened. Write to \(Support.email).") }
        return replyHandler(true, nil)
      }
      do {
        let message = try Support.message(kind: path, text: form["text"] ?? "", reply: form["reply"] ?? "")
        return Support.consent(window) { ok in
          guard ok else { return replyHandler(false, nil) }
          Task { @MainActor in
            do { replyHandler(try await Support.send(message), nil) } catch { replyHandler(nil, error.localizedDescription) }
          }
        }
      } catch { return replyHandler(nil, error.localizedDescription) }
    #if SELFTEST
    case "agree": Support.agree = path == "yes"; return replyHandler(true, nil)
    case "explainonline": return replyHandler(explain(NSError(domain: NSCocoaErrorDomain, code: NSFileReadUnknownError, userInfo: [NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(EDEADLK))])), nil)
    case "requests": return replyHandler(Support.requests, nil)
    #endif
    default: break
    }
    DispatchQueue.global(qos: .userInitiated).async {
      let result = Result { () -> Any in
        let fm = FileManager.default
        switch op {
        case "readdir":
          return try fm.contentsOfDirectory(at: resolve(path), includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]).map { u -> [String: Any] in
            let dir = (try? u.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            return ["name": u.lastPathComponent, "isDirectory": dir, "isFile": !dir] }
        case "stat":
          let a = try fm.attributesOfItem(atPath: resolve(path).path)
          return ["online": onlineOnly(resolve(path).path), "size": a[.size] as? Int ?? 0, "mtimeMs": ((a[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0) * 1000]
        case "find":
          let root = resolve(path); _ = try fm.contentsOfDirectory(atPath: root.path)  // says why if the folder itself cannot be read
          let next = Search(root)
          DispatchQueue.main.sync { self.search?.stop(); self.search = next }
          DispatchQueue.global(qos: .userInitiated).async { next.run() }
          return true
        case "exists": return fm.fileExists(atPath: resolve(path).path)
        case "save":
          let file = try printFile(path)
          guard file.deletingLastPathComponent().path == saveFolder.resolvingSymlinksInPath().path, let data = Data(base64Encoded: q["data"] as? String ?? "") else { throw Fail(text: "That file cannot be saved.") }
          try fm.createDirectory(at: saveFolder, withIntermediateDirectories: true)
          try data.write(to: file, options: [.withoutOverwriting]); return true
        default: throw Fail(text: "Unknown request")
        }
      }
      DispatchQueue.main.async { switch result { case .success(let v): replyHandler(v, nil); case .failure(let e): replyHandler(nil, explain(e)) } }
    }
  }

  @objc func openSupport(_ sender: Any?) { web.evaluateJavaScript("window.openSupport()") }

  func buildMenu() {
    let bar = NSMenu()
    func add(_ title: String, _ items: [(String, Selector, String)]) {
      let m = NSMenu(title: title); for (t, s, k) in items { m.addItem(withTitle: t, action: s, keyEquivalent: k) }
      let i = NSMenuItem(); i.submenu = m; bar.addItem(i)
    }
    add("Brimlook", [("About Brimlook", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), ""), ("Hide Brimlook", #selector(NSApplication.hide(_:)), "h"), ("Quit Brimlook", #selector(NSApplication.terminate(_:)), "q")])
    add("Edit", [("Undo", Selector(("undo:")), "z"), ("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"), ("Paste", #selector(NSText.paste(_:)), "v"), ("Select All", #selector(NSText.selectAll(_:)), "a")])
    add("Window", [("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"), ("Close", #selector(NSWindow.performClose(_:)), "w")])
    add("Help", [("Brimlook Help and Feedback", #selector(openSupport(_:)), "?")])
    NSApp.mainMenu = bar
  }
}
let app = NSApplication.shared, delegate = App()
app.delegate = delegate; app.setActivationPolicy(.regular)
#if SELFTEST
func selfTest() {
  guard delegate.ready else { return DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: selfTest) }  // wait for the page
  let out = URL(fileURLWithPath: CommandLine.arguments[1])
  delegate.web.callAsyncJavaScript(CommandLine.arguments[2], arguments: [:], in: nil, in: .page) { r in
    var text = "\(r)"; if case .success(let v) = r { text = "\(v)" }
    try? text.write(to: out.appendingPathComponent("test.txt"), atomically: true, encoding: .utf8)
    delegate.web.takeSnapshot(with: nil) { img, _ in
      if let t = img?.tiffRepresentation, let b = NSBitmapImageRep(data: t)?.representation(using: .png, properties: [:]) { try? b.write(to: out.appendingPathComponent("test.png")) }
      exit(0) } }
}
DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: selfTest)
#endif
app.run()
