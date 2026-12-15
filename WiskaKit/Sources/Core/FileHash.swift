import CryptoKit
import Foundation

public enum FileHash {
    /// The file's SHA-256 as lowercase hex, read in 8 MB pieces (model files are gigabytes).
    /// Slow on a large file: call it off the main thread.
    public static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let data = try handle.read(upToCount: 8 << 20), !data.isEmpty { hasher.update(data: data) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
