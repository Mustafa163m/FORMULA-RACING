import Foundation
import SwiftUI

enum SendMode: String, CaseIterable, Identifiable {
    case auto, agent, chat
    var id: String { rawValue }
    var title: String { self == .auto ? "تلقائي" : self == .agent ? "للوكيل" : "محادثة" }
}

@MainActor
final class Store: ObservableObject {
    @Published var token = Keychain.read()
    @Published var keys: [String: String] = [:]
    @Published var config: AgentConfig?
    @Published var teams: [String: Roster] = [:]
    @Published var states: [String: TaskState] = [:]
    @Published var tasks: [RemoteTask] = []
    @Published var history: [ChatEntry] = [] { didSet { saveHistory() } }
    @Published var runs: [WorkflowRun] = []
    @Published var pulls: [PullRequest] = []
    @Published var usage: [String: Int] = [:]
    @Published var exhausted: [String] = []
    @Published var lastError = ""
    @Published var loading = false
    @Published var sending = false
    @Published var thinking = false
    @Published var updated: Date?

    let demo = UserDefaults.standard.bool(forKey: "demo")
    private var blobs: [String: Data] = [:]
    private var reporting = false

    var connected: Bool { demo || !token.isEmpty }
    var client: GitHubClient { GitHubClient(token: token) }
    var activeRuns: [WorkflowRun] { runs.filter { $0.status != "completed" } }
    var isBusy: Bool { !activeRuns.isEmpty }
    var enabled: Bool { config?.enabled ?? false }
    var endpoints: [Endpoint] { Assistant.endpoints(config, keys: keys) }
    var latestReport: ChatEntry? { history.last { $0.role == .report } }

    /// The team that still has work, otherwise the newest one.
    var currentTeam: (name: String, roster: Roster)? {
        let names = teams.keys.sorted()
        let open = names.last { name in
            teams[name]!.tasks.contains { !Status.isFinal(states[$0.id]?.status ?? "") }
        }
        guard let name = open ?? names.last, let roster = teams[name] else { return nil }
        return (name, roster)
    }

    var agentCount: Int { teams.values.reduce(0) { $0 + $1.agents.count } }

    init() {
        if demo {
            DemoData.fill(self)
            return
        }
        if let data = UserDefaults.standard.data(forKey: "history"),
           let saved = try? JSONDecoder().decode([ChatEntry].self, from: data) {
            history = saved
        }
        for info in ProviderInfo.all {
            keys[info.id] = Keychain.read("ai-\(info.id)")
        }
    }

    private func saveHistory() {
        guard !demo, let data = try? JSONEncoder().encode(Array(history.suffix(200))) else { return }
        UserDefaults.standard.set(data, forKey: "history")
    }

    func clearHistory() { history = [] }

    func setKey(_ value: String, for provider: String) {
        let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
        Keychain.save(clean, account: "ai-\(provider)")
        keys[provider] = clean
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
        config = nil; teams = [:]; states = [:]; tasks = []; runs = []; pulls = []
        usage = [:]; exhausted = []
    }

    private func cached(_ sha: String) async throws -> Data {
        if let data = blobs[sha] { return data }
        let data = try await client.blob(sha)
        blobs[sha] = data
        return data
    }

    /// A manager is "done" once it has planned; the request is done only when its team is.
    func status(of id: String) -> String {
        let own = states[id]?.status ?? "waiting"
        guard let team = teams[id], own == "done" else { return own }
        if team.tasks.contains(where: { !Status.isFinal(states[$0.id]?.status ?? "") }) { return "in_progress" }
        return team.tasks.allSatisfy { states[$0.id]?.status == "done" } ? "done" : "partial"
    }

    // MARK: reading

    func refresh() async {
        guard !demo, connected, !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let decoder = JSONDecoder()
            let main = try await client.tree(GitHubClient.branch)
            var found: [RemoteTask] = []
            for item in main.tree where item.type == "blob" {
                if item.path == "agent/config.json" {
                    config = try decoder.decode(AgentConfig.self, from: try await cached(item.sha))
                } else if item.path.hasPrefix("agent/tasks/msg-") && item.path.hasSuffix(".md") {
                    let id = String(item.path.dropFirst("agent/tasks/".count).dropLast(3))
                    let text = String(decoding: try await cached(item.sha), as: UTF8.self)
                    found.append(RemoteTask(id: id, text: Self.body(text),
                                            isTeam: text.contains("\nkind: manager\n")))
                }
            }
            var newStates: [String: TaskState] = [:]
            var newTeams: [String: Roster] = [:]
            var reports: [String: String] = [:]
            var today: [String: Any] = [:]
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
                            newTeams[String(item.path.dropFirst(5).dropLast(5))] = team
                        }
                    } else if item.path.hasPrefix("reports/") {
                        reports[String(item.path.dropFirst(8).dropLast(3))] = item.sha
                    } else if item.path == "usage.json" {
                        let all = try? JSONSerialization.jsonObject(with: try await cached(item.sha)) as? [String: Any]
                        today = all?[Stamp.day()] as? [String: Any] ?? [:]
                    }
                }
            }
            states = newStates
            teams = newTeams
            tasks = found.sorted { $0.id < $1.id }
            usage = today.compactMapValues { $0 as? Int }
            exhausted = today["_exhausted"] as? [String] ?? []
            runs = try await client.runs()
            pulls = try await client.pulls()
            updated = Date()
            lastError = ""
            await writeReports(reports)
        } catch {
            lastError = error.localizedDescription
        }
    }

    private static func body(_ text: String) -> String {
        let parts = text.components(separatedBy: "\n---\n")
        let body = text.hasPrefix("---\n") && parts.count > 1 ? parts.dropFirst().joined(separator: "\n---\n") : text
        return body.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// When a task ends, the app's AI turns the agent's log into a readable report, once.
    /// This happens only while the app is open.
    private func writeReports(_ files: [String: String]) async {
        guard !reporting else { return }
        reporting = true
        defer { reporting = false }
        var finished: [(RemoteTask, String)] = []
        for task in tasks {
            if task.isTeam {
                if let sha = files["\(task.id)-final"] { finished.append((task, sha)) }
            } else if Status.isFinal(states[task.id]?.status ?? ""), let sha = files[task.id] {
                finished.append((task, sha))
            }
        }
        let defaults = UserDefaults.standard
        // First launch: old tasks are not news.
        guard let saved = defaults.stringArray(forKey: "reported") else {
            defaults.set(finished.map { $0.0.id }, forKey: "reported")
            return
        }
        var reported = Set(saved)
        for (task, sha) in finished where !reported.contains(task.id) {
            guard let data = try? await cached(sha) else { continue }
            let raw = String(decoding: data, as: UTF8.self)
            var text = String(raw.prefix(4000))
            var model: String? = nil
            if let written = try? await Assistant.report(endpoints, request: task.text, raw: raw) {
                text = written.0
                model = written.1
            }
            history.append(ChatEntry(role: .report, text: text, taskID: task.id, model: model))
            reported.insert(task.id)
            defaults.set(Array(reported), forKey: "reported")
        }
    }

    // MARK: talking

    private func statusSummary() -> String {
        var lines = ["الوكيل: \(enabled ? "مفعّل" : "متوقف")، \(isBusy ? "يشتغل هسه" : "ما يشتغل هسه")"]
        for task in tasks.suffix(5) {
            let state = states[task.id]
            let note = state?.summary?.isEmpty == false ? state!.summary! : (state?.reason ?? "")
            lines.append("- \(task.text.prefix(80)): \(Status.title(status(of: task.id))). \(note.prefix(200))")
        }
        if let team = currentTeam {
            let done = team.roster.tasks.filter { states[$0.id]?.status == "done" }.count
            lines.append("الفريق الحالي: \(team.roster.agents.count) وكيل، \(done) من \(team.roster.tasks.count) مهمة مكتملة")
        }
        return lines.joined(separator: "\n")
    }

    func submit(_ text: String, mode: SendMode, big: Bool) async -> Bool {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !sending, !thinking else { return false }
        let entry = ChatEntry(role: .user, text: clean)
        history.append(entry)
        if mode == .agent {
            await sendTask(clean, big: big, entry: entry.id)
            return true
        }
        let available = endpoints
        if available.isEmpty {
            history.append(ChatEntry(role: .note, text: "ماكو ذكاء مفعّل بالتطبيق. ضيف مفتاح ووافق على موديل من الإعدادات، أو أرسل الرسالة للوكيل مباشرة.", pending: clean))
            return true
        }
        thinking = true
        defer { thinking = false }
        do {
            let (decision, model) = try await Assistant.decide(available, history: history, status: statusSummary())
            if decision.isTask && mode == .auto {
                if !decision.text.isEmpty {
                    history.append(ChatEntry(role: .assistant, text: decision.text, model: model))
                }
                let full = decision.brief.isEmpty || decision.brief == clean
                    ? clean : "\(clean)\n\nتفاصيل من المحادثة:\n\(decision.brief)"
                await sendTask(full, big: decision.big || big, entry: entry.id)
            } else {
                history.append(ChatEntry(role: .assistant, text: decision.text, model: model))
            }
        } catch {
            history.append(ChatEntry(role: .note, text: "ما گدر الذكاء يرد:\n\(error.localizedDescription)", pending: clean))
        }
        return true
    }

    /// Turns a kept request into an agent task.
    func forward(_ entry: ChatEntry) async {
        guard let text = entry.pending, let index = history.firstIndex(where: { $0.id == entry.id }) else { return }
        history[index].pending = nil
        let request = history[..<index].last { $0.role == .user && $0.text == text }
        await sendTask(text, big: false, entry: request?.id)
    }

    /// A message is a task file; committing it starts the agent on GitHub.
    private func sendTask(_ text: String, big: Bool, entry: String?) async {
        sending = true
        defer { sending = false }
        let id = "msg-" + Stamp.now()
        let title = String(text.prefix(60)).replacingOccurrences(of: "\n", with: " ")
        // A big task goes to a manager that splits it between specialists.
        let file = "---\ntitle: \(title)\nkind: \(big ? "manager" : "chat")\n---\n\(text)\n"
        var sent = demo
        if !demo {
            sent = await act {
                try await client.write("agent/tasks/\(id).md", text: file, message: "app: new message")
            }
        }
        if sent {
            if let index = history.firstIndex(where: { $0.id == entry }) { history[index].taskID = id }
        } else {
            history.append(ChatEntry(role: .note, text: "ما وصلت للوكيل: \(lastError)", pending: text))
        }
    }

    // MARK: control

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

    /// Edits one value of agent/config.json and leaves the rest of the file as it is.
    private func editConfig(_ pattern: String, _ replacement: String, message: String) async throws {
        let current = try await client.file("agent/config.json")
        var text = String(decoding: current.data, as: UTF8.self)
        guard let range = text.range(of: pattern, options: .regularExpression) else {
            throw APIError(status: 0, message: "config.json مو بالشكل المتوقع")
        }
        text.replaceSubrange(range, with: replacement)
        try await client.write("agent/config.json", text: text, message: message, sha: current.sha)
    }

    /// Changing trigger.txt starts a run that continues the queue.
    func wake() async {
        if !enabled {
            await setEnabled(true)
            return
        }
        _ = await act {
            let current = try await client.file("agent/tasks/trigger.txt")
            try await client.write("agent/tasks/trigger.txt", text: "\(Stamp.now().filter(\.isNumber))\n",
                                   message: "app: continue the queue", sha: current.sha)
        }
    }

    func setEnabled(_ value: Bool) async {
        _ = await act {
            try await editConfig("\"enabled\"\\s*:\\s*(true|false)", "\"enabled\": \(value)",
                                 message: value ? "app: start the agent" : "app: stop the agent")
            if !value {
                for run in try await client.runs() where run.status != "completed" && run.name == "AI agent" {
                    try? await client.cancel(run: run.id)
                }
            }
        }
    }

    /// The owner's approval: these models may be called, by the agent and by the app.
    func setApproval(_ provider: String, approved: Bool) async {
        guard let config, config.providers[provider]?.isFree == true else { return }
        var list = config.approved.filter { !$0.hasPrefix("\(provider):") }
        if approved { list += config.models(of: provider).map(\.id) }
        let lines = list.map { "    \"\($0)\"" }.joined(separator: ",\n")
        let value = list.isEmpty ? "\"approved\": []" : "\"approved\": [\n\(lines)\n  ]"
        _ = await act {
            try await editConfig("\"approved\"\\s*:\\s*(\\[[^\\]]*\\]|\"[^\"]*\")", value,
                                 message: "app: \(approved ? "approve" : "withdraw") \(provider)")
        }
    }

    func cancel(_ run: WorkflowRun) async {
        _ = await act { try await client.cancel(run: run.id) }
    }
}
