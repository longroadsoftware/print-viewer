import Foundation

/// True when only the name is on this Mac and the contents are still in the cloud. Checking does not download anything.
func onlineOnly(_ path: String) -> Bool { var s = stat(); return lstat(path, &s) == 0 && s.st_flags & UInt32(SF_DATALESS) != 0 }

/// Finds every 3MF, STL and G-code file under a folder, however deep. It only reads names, sizes and dates.
/// The page asks for what is new a few times a second, so results show while the search runs.
final class Search {
  let root: URL
  private let lock = NSLock()
  private var items: [[String: Any]] = [], checked = 0, blocked = 0, done = false, stopped = false
  init(_ root: URL) { self.root = root }

  func stop() { lock.withLock { stopped = true } }
  /// What was found after the first `from` files, and how far the search is.
  func news(from: Int) -> [String: Any] {
    lock.withLock { ["root": root.path, "items": Array(items.dropFirst(max(0, from))), "checked": checked, "blocked": blocked, "done": done, "stopped": stopped] }
  }

  /// The chosen folder, and, when it holds the home folder, the iCloud Drive and cloud storage folders hidden in Library.
  private var places: [URL] {
    let home = FileManager.default.homeDirectoryForCurrentUser.resolvingSymlinksInPath()
    guard (home.path + "/").hasPrefix(root.path == "/" ? "/" : root.path + "/") else { return [root] }
    return [root] + ["Library/Mobile Documents/com~apple~CloudDocs", "Library/CloudStorage"].map { home.appendingPathComponent($0, isDirectory: true) }.filter { FileManager.default.fileExists(atPath: $0.path) }
  }

  func run() {
    defer { lock.withLock { done = true } }
    let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey, .fileResourceIdentifierKey]
    // From the top of the disk, leave out the system's own folders and other drives.
    let skip: Set<String> = root.path == "/" ? ["/System", "/Library", "/Volumes", "/private", "/dev", "/cores"] : []
    var seen = Set<NSObject>()
    for place in places {
      guard let walk = FileManager.default.enumerator(at: place, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles, .skipsPackageDescendants], errorHandler: { _, _ in
        self.lock.withLock { self.blocked += 1 }; return true }) else { continue }
      while let url = autoreleasepool(invoking: { walk.nextObject() as? URL }) {
        if lock.withLock({ checked += 1; return stopped }) { return }
        if skip.contains(url.path) { walk.skipDescendants(); continue }
        guard kinds.contains(url.pathExtension.lowercased()), let v = try? url.resourceValues(forKeys: keys), v.isRegularFile == true else { continue }
        if let id = v.fileResourceIdentifier as? NSObject, !seen.insert(id).inserted { continue }
        let item: [String: Any] = ["path": url.path, "size": v.fileSize ?? 0, "online": onlineOnly(url.path), "at": (v.contentModificationDate?.timeIntervalSince1970 ?? 0) * 1000]
        lock.withLock { items.append(item) }
      }
    }
  }
}
