import Foundation

struct APIError: LocalizedError {
    let status: Int
    let message: String
    var errorDescription: String? {
        switch status {
        case 401: return "الرمز غير صحيح أو انتهت صلاحيته"
        case 403: return "الرمز ما عنده صلاحية كافية، أو انتهى حد الطلبات"
        case 404: return "غير موجود: \(message)"
        default: return "خطأ GitHub \(status): \(message)"
        }
    }
}

/// The only server the app talks to is api.github.com.
struct GitHubClient {
    static let repository = "Mustafa163m/FORMULA-RACING"
    static let branch = "ai-agent-development"
    static let stateBranch = "agent-state"
    let token: String

    private func send(_ method: String, _ path: String, body: [String: Any]? = nil) async throws -> Data {
        guard let url = URL(string: "https://api.github.com/repos/\(Self.repository)/\(path)") else {
            throw APIError(status: 0, message: "bad address")
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        if let body { request.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            throw APIError(status: status, message: json?["message"] as? String ?? "")
        }
        return data
    }

    func get<T: Decodable>(_ type: T.Type, _ path: String) async throws -> T {
        try JSONDecoder().decode(T.self, from: try await send("GET", path))
    }

    // MARK: files

    private struct FileContent: Decodable { let content: String; let sha: String }
    struct Tree: Decodable {
        struct Item: Decodable { let path: String; let type: String; let sha: String }
        let tree: [Item]
    }
    private struct Blob: Decodable { let content: String }

    private static func decode(_ base64: String) -> Data {
        Data(base64Encoded: base64, options: .ignoreUnknownCharacters) ?? Data()
    }

    func file(_ path: String, ref: String = branch) async throws -> (data: Data, sha: String) {
        let found = try await get(FileContent.self, "contents/\(path)?ref=\(ref)")
        return (Self.decode(found.content), found.sha)
    }

    func tree(_ ref: String) async throws -> Tree {
        try await get(Tree.self, "git/trees/\(ref)?recursive=1")
    }

    func blob(_ sha: String) async throws -> Data {
        Self.decode(try await get(Blob.self, "git/blobs/\(sha)").content)
    }

    func write(_ path: String, text: String, message: String, sha: String? = nil) async throws {
        var body: [String: Any] = ["message": message, "branch": Self.branch,
                                   "content": Data(text.utf8).base64EncodedString()]
        if let sha { body["sha"] = sha }
        _ = try await send("PUT", "contents/\(path)", body: body)
    }

    // MARK: runs and pull requests

    private struct Runs: Decodable { let workflow_runs: [WorkflowRun] }

    func runs() async throws -> [WorkflowRun] {
        try await get(Runs.self, "actions/runs?branch=\(Self.branch)&per_page=20").workflow_runs
    }

    func cancel(run id: Int) async throws {
        _ = try await send("POST", "actions/runs/\(id)/cancel")
    }

    func pulls() async throws -> [PullRequest] {
        try await get([PullRequest].self, "pulls?state=open&per_page=20")
    }
}
