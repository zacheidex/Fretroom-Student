#if os(iOS)
import Foundation

// The user enters the studio address on their own device. The selected audio and selected lesson context
// are uploaded. Resolve the short link before sending any audio.
enum StudentRoomReview {
    struct Failure: LocalizedError {
        let reason: String
        var errorDescription: String? { reason }
    }

    static func request(address: String, teachers: String, audio: Data, lesson: String? = nil) async throws -> [String: Any] {
        let full = ["listen-classical-full","listen-classical-romance-full"].contains(teachers)
        let listening = full || ["listen-classical","listen-classical-romance"].contains(teachers)
        guard let entry = URL(string: address), let host = entry.host?.lowercased(),
              entry.user == nil, entry.password == nil, entry.query == nil, entry.fragment == nil,
              entry.scheme == "https" || (entry.scheme == "http" && isLocal(host)),
              entry.path == "/studio" || entry.lastPathComponent == "studio.html",
              audio.count >= 44, audio.count <= (full ? 58_000_000 : 8_000_000), audio.prefix(4) == Data("RIFF".utf8),
              !teachers.isEmpty, listening || teachers.split(separator: ",").allSatisfy({ ["jun","maya","theo","sora"].contains(String($0)) })
        else { throw Failure(reason: "Enter a private studio address ending in /studio or /studio.html.") }

        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        var lookup = URLRequest(url: entry)
        lookup.httpMethod = "HEAD"
        lookup.timeoutInterval = 10
        let (_, response) = try await session.data(for: lookup)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              let resolved = http.url, resolved.scheme == entry.scheme, resolved.host?.lowercased() == host,
              resolved.port == entry.port, resolved.lastPathComponent == "studio.html"
        else { throw Failure(reason: "Could not reach the private studio on this Wi-Fi.") }
        let endpoint = resolved.deletingLastPathComponent().appendingPathComponent("api").appendingPathComponent(listening ? "listen" : "analyze")
        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.httpBody = audio
        req.timeoutInterval = full ? 300 : 180
        req.setValue("audio/wav", forHTTPHeaderField: "Content-Type")
        req.setValue(teachers, forHTTPHeaderField: "X-Fretroom-Teachers")
        if listening, let lesson {
            guard lesson.utf8.count <= 4096, Data(base64Encoded: lesson) != nil else {
                throw Failure(reason: "Save the lesson settings again.")
            }
            req.setValue(lesson, forHTTPHeaderField: "X-Fretroom-Lesson")
        }
        let (data, result) = try await session.data(for: req, delegate: RefuseRedirect())
        guard let body = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw Failure(reason: "The studio returned an unreadable review.")
        }
        guard (result as? HTTPURLResponse)?.statusCode == 200, body[listening ? "status" : "coaches"] != nil else {
            throw Failure(reason: body["error"] as? String ?? "The studio could not review this take.")
        }
        return body
    }

    private static func isLocal(_ host: String) -> Bool {
        if host.hasSuffix(".local") || host == "localhost" { return true }
        let pieces = host.split(separator: ".", omittingEmptySubsequences: false)
        let n = pieces.compactMap { UInt8($0) }
        guard pieces.count == 4, n.count == 4 else { return false }
        return n[0] == 10 || n[0] == 127 || (n[0] == 192 && n[1] == 168) || (n[0] == 172 && (16...31).contains(n[1]))
    }
    nonisolated private final class RefuseRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }
}
#endif
