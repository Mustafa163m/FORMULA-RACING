import Foundation

struct AgentConfig: Decodable {
    struct Provider: Decodable {
        var type: String? = nil
        let model: String?
        let max_requests_per_day: Int?
        var usd_per_mtok_input: Double? = nil
        var usd_per_mtok_output: Double? = nil
        var isFree: Bool { usd_per_mtok_input == 0 && usd_per_mtok_output == 0 }
    }
    let enabled: Bool?
    let provider: String
    let approved: String?
    let providers: [String: Provider]

    var model: String { providers[provider]?.model ?? "-" }
    /// Only models with a zero price can be chosen from the app.
    var freeProviders: [String] {
        providers.filter { $0.value.type == nil && $0.value.isFree }.keys.sorted()
    }
    var dailyLimit: Int? { providers[provider]?.max_requests_per_day }
}

struct TaskState: Decodable {
    struct Tokens: Decodable { let prompt: Int; let completion: Int }
    struct Step: Decodable { let text: String; let done: Bool? }
    let task_id: String
    let title: String?
    let status: String
    let reason: String?
    let summary: String?
    let rounds: Int?
    let tokens: Tokens?
    let plan: [Step]?
    let files_changed: [String]?
    let pr_url: String?
    let updated_at: String?
}

struct Roster: Decodable {
    struct Member: Decodable { let name: String; let mission: String }
    struct Job: Decodable { let id: String; let agent: String; let title: String; let body: String }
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

struct ChatMessage: Identifiable {
    let id: String
    let text: String
    let state: TaskState?
    var date: Date? {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(identifier: "UTC")
        format.dateFormat = "'msg-'yyyyMMdd-HHmmss"
        return format.date(from: id)
    }
}
