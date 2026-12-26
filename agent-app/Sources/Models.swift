import Foundation

struct AgentConfig: Decodable {
    struct Provider: Decodable {
        var type: String? = nil
        var model: String? = nil
        var shared_bucket: String? = nil
        var usd_per_mtok_input: Double? = nil
        var usd_per_mtok_output: Double? = nil
        var isFree: Bool { usd_per_mtok_input == 0 && usd_per_mtok_output == 0 }
    }
    struct PoolItem: Decodable {
        let provider: String
        let model: String
        var tier: Int? = nil
        var rpd: Int? = nil
        var id: String { "\(provider):\(model)" }
    }
    let enabled: Bool?
    let providers: [String: Provider]
    var pool: [PoolItem]
    var approved: [String]
    var parallel: Int?

    func isApproved(_ item: PoolItem) -> Bool {
        approved.contains(item.id) || approved.contains("\(item.provider):*")
    }
    var approvedModels: [PoolItem] { pool.filter(isApproved) }
    func models(of provider: String) -> [PoolItem] { pool.filter { $0.provider == provider } }
    /// Providers with one daily quota for all models are counted together.
    func bucket(_ item: PoolItem) -> String { providers[item.provider]?.shared_bucket ?? item.id }
}

extension AgentConfig {
    private enum Keys: String, CodingKey { case enabled, providers, pool, approved, parallel }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Keys.self)
        enabled = try box.decodeIfPresent(Bool.self, forKey: .enabled)
        providers = try box.decode([String: Provider].self, forKey: .providers)
        pool = try box.decodeIfPresent([PoolItem].self, forKey: .pool) ?? []
        parallel = try box.decodeIfPresent(Int.self, forKey: .parallel)
        if let list = try? box.decode([String].self, forKey: .approved) {
            approved = list
        } else {
            let single = (try? box.decode(String.self, forKey: .approved)) ?? ""
            approved = single.isEmpty ? [] : [single]
        }
    }
}

struct TaskState: Decodable {
    struct Step: Decodable { let text: String; let done: Bool? }
    let task_id: String
    let title: String?
    let status: String
    let reason: String?
    let summary: String?
    let rounds: Int?
    let plan: [Step]?
    let files_changed: [String]?
    let pr_url: String?
    let updated_at: String?
}

/// A message that was sent to the agent: a task file in the repository.
struct RemoteTask: Identifiable {
    let id: String
    let text: String
    let isTeam: Bool
    var date: Date { Stamp.date(of: id) ?? .distantPast }
}

struct Roster: Decodable {
    struct Member: Decodable { let name: String; let mission: String }
    struct Job: Decodable, Identifiable {
        let id: String
        let agent: String
        let title: String
        let body: String
        var phase: Int? = nil
    }
    let agents: [String: Member]
    let tasks: [Job]
}

struct WorkflowRun: Decodable, Identifiable {
    let id: Int
    let name: String?
    let status: String
    let conclusion: String?
    let created_at: String
    let html_url: String
    let head_branch: String?
    var shown: String { status == "completed" ? (conclusion ?? status) : status }
}

struct PullRequest: Decodable, Identifiable {
    struct Ref: Decodable { let ref: String }
    let id: Int
    let number: Int
    let title: String
    let html_url: String
    let draft: Bool?
    let head: Ref
}

/// One line of the conversation kept on this phone.
struct ChatEntry: Codable, Identifiable {
    enum Role: String, Codable { case user, assistant, report, note }
    var id = UUID().uuidString
    var role: Role
    var text: String
    var date = Date()
    var taskID: String? = nil
    var model: String? = nil
    /// A request that did not reach anyone yet and can still be sent to the agent.
    var pending: String? = nil
}

enum Stamp {
    static func formatter(_ pattern: String) -> DateFormatter {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(identifier: "UTC")
        format.dateFormat = pattern
        return format
    }
    static func now() -> String { formatter("yyyyMMdd-HHmmss").string(from: Date()) }
    static func day() -> String { formatter("yyyy-MM-dd").string(from: Date()) }
    static func date(of taskID: String) -> Date? {
        formatter("'msg-'yyyyMMdd-HHmmss").date(from: taskID)
    }
}
