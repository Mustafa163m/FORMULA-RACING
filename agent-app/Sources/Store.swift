import Foundation
import SwiftUI

@MainActor
final class Store: ObservableObject {
    @Published var token = Keychain.read()
    @Published var config: AgentConfig?
    @Published var roster: Roster?
    @Published var states: [String: TaskState] = [:]
    @Published var messages: [ChatMessage] = []
    @Published var runs: [WorkflowRun] = []
    @Published var pulls: [PullRequest] = []
    @Published var requestsToday = 0
    @Published var lastError = ""
    @Published var loading = false
    @Published var sending = false
    @Published var updated: Date?

    let demo = UserDefaults.standard.bool(forKey: "demo")
    private var blobs: [String: Data] = [:]

    var connected: Bool { demo || !token.isEmpty }
    var client: GitHubClient { GitHubClient(token: token) }
    var activeRuns: [WorkflowRun] { runs.filter { $0.status != "completed" } }
    var isBusy: Bool { !activeRuns.isEmpty }
    var doneCount: Int { roster?.tasks.filter { states[$0.id]?.status == "done" }.count ?? 0 }
    var latestReply: ChatMessage? { messages.last { $0.state != nil } }

    init() {
        if demo { DemoData.fill(self) }
    }

    func connect(_ value: String) async {
        let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
        Keychain.save(clean)
        token = clean
        blobs = [:]
        await refresh()
    }

    func disconnect() {
        Keychain.save("")
        token = ""
        config = nil; roster = nil; states = [:]; messages = []; runs = []; pulls = []
    }

    private func cached(_ sha: String) async throws -> Data {
        if let data = blobs[sha] { return data }
        let data = try await client.blob(sha)
        blobs[sha] = data
        return data
    }

    func refresh() async {
        guard !demo, connected, !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let decoder = JSONDecoder()
            let main = try await client.tree(GitHubClient.branch)
            var texts: [String: String] = [:]
            for item in main.tree where item.type == "blob" {
                if item.path == "agent/config.json" {
                    config = try decoder.decode(AgentConfig.self, from: try await cached(item.sha))
                } else if item.path.hasPrefix("agent/tasks/msg-") && item.path.hasSuffix(".md") {
                    let id = String(item.path.dropFirst("agent/tasks/".count).dropLast(3))
                    texts[id] = Self.body(String(decoding: try await cached(item.sha), as: UTF8.self))
                }
            }
            var newStates: [String: TaskState] = [:]
            var members: [String: Roster.Member] = [:]
            var jobs: [Roster.Job] = []
            var used = 0
            // The state branch appears after the agent's first run.
            if let saved = try? await client.tree(GitHubClient.stateBranch) {
                for item in saved.tree where item.type == "blob" {
                    if item.path.hasPrefix("state/") {
                        if let state = try? decoder.decode(TaskState.self, from: try await cached(item.sha)) {
                            newStates[state.task_id] = state
                        }
                    } else if item.path.hasPrefix("team/") {
                        // One roster per team: the main one and one per big task.
                        if let team = try? decoder.decode(Roster.self, from: try await cached(item.sha)) {
                            let project = item.path.dropFirst(5).dropLast(5)
                            for (key, member) in team.agents { members["\(project)/\(key)"] = member }
                            jobs += team.tasks.map {
                                Roster.Job(id: $0.id, agent: "\(project)/\($0.agent)", title: $0.title, body: $0.body)
                            }
                        }
                    } else if item.path == "usage.json" {
                        let usage = try? decoder.decode([String: [String: Int]].self, from: try await cached(item.sha))
                        used = usage?[Self.utcDay()]?[config?.provider ?? ""] ?? 0
                    }
                }
            }
            states = newStates
            roster = jobs.isEmpty ? nil : Roster(agents: members, tasks: jobs)
            requestsToday = used
            messages = texts.keys.sorted().map { ChatMessage(id: $0, text: texts[$0] ?? "", state: newStates[$0]) }
            runs = try await client.runs()
            pulls = try await client.pulls()
            updated = Date()
            lastError = ""
        } catch {
            lastError = error.localizedDescription
        }
    }

    private static func body(_ text: String) -> String {
        let parts = text.components(separatedBy: "\n---\n")
        let body = text.hasPrefix("---\n") && parts.count > 1 ? parts.dropFirst().joined(separator: "\n---\n") : text
        return body.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func utcDay() -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(identifier: "UTC")
        format.dateFormat = "yyyy-MM-dd"
        return format.string(from: Date())
    }

    private static func stamp() -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(identifier: "UTC")
        format.dateFormat = "yyyyMMdd-HHmmss"
        return format.string(from: Date())
    }

    private func act(_ work: () async throws -> Void) async -> Bool {
        do {
            try await work()
            lastError = ""
        } catch {
            lastError = error.localizedDescription
            return false
        }
        await refresh()
        return true
    }

    /// A message is a task file; committing it starts the agent on GitHub.
    func send(_ text: String, big: Bool = false) async -> Bool {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !sending else { return false }
        sending = true
        defer { sending = false }
        let id = "msg-" + Self.stamp()
        if demo {
            messages.append(ChatMessage(id: id, text: clean, state: nil))
            return true
        }
        let title = String(clean.prefix(60)).replacingOccurrences(of: "\n", with: " ")
        // A big task goes to a manager that splits it between specialists.
        let file = "---\ntitle: \(title)\nkind: \(big ? "manager" : "chat")\n---\n\(clean)\n"
        return await act {
            try await client.write("agent/tasks/\(id).md", text: file, message: "app: new message")
        }
    }

    /// Changing trigger.txt starts a run that continues the queue.
    func wake() async {
        _ = await act {
            let current = try await client.file("agent/tasks/trigger.txt")
            try await client.write("agent/tasks/trigger.txt", text: "\(Self.stamp().filter(\.isNumber))\n",
                                   message: "app: continue the queue", sha: current.sha)
        }
    }

    func setEnabled(_ value: Bool) async {
        _ = await act {
            let current = try await client.file("agent/config.json")
            var text = String(decoding: current.data, as: UTF8.self)
            text = text.replacingOccurrences(of: "\"enabled\": \(!value)", with: "\"enabled\": \(value)")
            try await client.write("agent/config.json", text: text,
                                   message: value ? "app: start the agent" : "app: stop the agent", sha: current.sha)
            if !value {
                for run in try await client.runs() where run.status != "completed" && run.name == "AI agent" {
                    try? await client.cancel(run: run.id)
                }
            }
        }
    }

    /// Choosing a model here is the owner's approval for it. Only free models are offered.
    func approve(_ name: String) async {
        guard let settings = config?.providers[name], let model = settings.model, settings.isFree else { return }
        _ = await act {
            let current = try await client.file("agent/config.json")
            var text = String(decoding: current.data, as: UTF8.self)
            for (key, value) in [("provider", name), ("approved", "\(name):\(model)")] {
                guard let range = text.range(of: "\"\(key)\": \"[^\"]*\"", options: .regularExpression) else { continue }
                text.replaceSubrange(range, with: "\"\(key)\": \"\(value)\"")
            }
            try await client.write("agent/config.json", text: text,
                                   message: "app: approve \(name):\(model)", sha: current.sha)
        }
    }

    func cancel(_ run: WorkflowRun) async {
        _ = await act { try await client.cancel(run: run.id) }
    }
}
