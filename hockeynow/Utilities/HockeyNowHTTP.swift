import Foundation
import CryptoKit

/// Drop-in replacement for `URLSession.shared.data(from:)`.
///
/// - Every successful (2xx) response is written to `~/Library/Caches/<bundle>/HockeyNowHTTP`.
/// - If a request fails (offline, timeout, DNS, or a 5xx from the server) the last good copy is returned
///   instead of an error, as long as it is younger than `maxStaleAge`.
/// - Cancelled requests are never answered from the cache.
/// - Whenever a cached copy is served, `HockeyNowHTTP.servedCachedData` is posted so the UI can show an
///   "offline – showing saved data" hint.
nonisolated enum HockeyNowHTTP {
    static let servedCachedData = Notification.Name("HockeyNowHTTPServedCachedData")
    static let maxStaleAge: TimeInterval = 7 * 24 * 3600
    private static let pruneAge: TimeInterval = 14 * 24 * 3600

    private static let directory: URL? = {
        guard let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let folder = base
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "HockeyNow", isDirectory: true)
            .appendingPathComponent("HockeyNowHTTP", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        pruneOldFiles(in: folder)
        return folder
    }()

    static func data(from url: URL) async throws -> (Data, URLResponse) {
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let http = response as? HTTPURLResponse else { return (data, response) }
            if (200..<300).contains(http.statusCode) {
                store(data, for: url)
            } else if http.statusCode >= 500, let cached = cachedCopy(for: url) {
                return cached
            }
            return (data, response)
        } catch {
            if error is CancellationError || (error as? URLError)?.code == .cancelled { throw error }
            if let cached = cachedCopy(for: url) { return cached }
            throw error
        }
    }

    /// Removes everything in the cache (wired to the existing "clear saved data" action if you want it).
    static func clear() {
        guard let directory else { return }
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for file in files { try? FileManager.default.removeItem(at: file) }
    }

    // MARK: - Internals

    private static func fileURL(for url: URL) -> URL? {
        guard let directory else { return nil }
        let digest = SHA256.hash(data: Data(url.absoluteString.utf8))
        let name = digest.prefix(16).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(name + ".cache")
    }

    private static func store(_ data: Data, for url: URL) {
        guard !data.isEmpty, let file = fileURL(for: url) else { return }
        try? data.write(to: file, options: .atomic)
    }

    private static func cachedCopy(for url: URL) -> (Data, URLResponse)? {
        guard let file = fileURL(for: url),
              let attributes = try? FileManager.default.attributesOfItem(atPath: file.path),
              let modified = attributes[.modificationDate] as? Date,
              Date().timeIntervalSince(modified) <= maxStaleAge,
              let data = try? Data(contentsOf: file), !data.isEmpty,
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                             headerFields: ["X-HockeyNow-Cache": "stale"]) else { return nil }
        NotificationCenter.default.post(name: servedCachedData, object: nil)
        return (data, response)
    }

    private static func pruneOldFiles(in folder: URL) {
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys)) ?? []
        for file in files {
            if let date = (try? file.resourceValues(forKeys: Set(keys)))?.contentModificationDate,
               Date().timeIntervalSince(date) > pruneAge {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }
}
