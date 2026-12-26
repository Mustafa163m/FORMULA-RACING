import Foundation

/// Sample data, used only when the app is started with "-demo YES" (screenshots).
enum DemoData {
    @MainActor
    static func fill(_ store: Store) {
        let free = AgentConfig.Provider(usd_per_mtok_input: 0, usd_per_mtok_output: 0)
        store.config = AgentConfig(enabled: true, providers: ["openrouter": free, "gemini": free],
                                   pool: [.init(provider: "gemini", model: "gemini-3.5-flash-lite", tier: 3),
                                          .init(provider: "openrouter", model: "openrouter/free", tier: 9, rpd: 50)],
                                   approved: ["gemini:gemini-3.5-flash-lite", "openrouter:openrouter/free"],
                                   parallel: 4)
        // Sample values only.
        store.usage = ["openrouter:openrouter/free": 18, "gemini:gemini-3.5-flash-lite": 7]
        let project = "msg-20261226-071500"
        let members = ["maps": Roster.Member(name: "باحث الخرائط", mission: "بيانات الشارع الحقيقية"),
                       "city": Roster.Member(name: "مصمم المدينة", mission: "المباني في Blender"),
                       "sky": Roster.Member(name: "مصمم السماء", mission: "الإضاءة والسماء"),
                       "fix": Roster.Member(name: "وكيل التصحيح", mission: "يفحص ويصلح كل مرحلة")]
        let jobs: [Roster.Job] = [
            .init(id: "\(project)--maps-1", agent: "maps", title: "جمع أبعاد الشارع", body: "مثال", phase: 1),
            .init(id: "\(project)--city-1", agent: "city", title: "نمذجة المباني", body: "مثال", phase: 2),
            .init(id: "\(project)--fix-1", agent: "fix", title: "تصحيح المرحلة 2", body: "مثال", phase: 2),
            .init(id: "\(project)--sky-1", agent: "sky", title: "سماء وقت الغروب", body: "مثال", phase: 3)]
        store.teams = [project: Roster(agents: members, tasks: jobs)]
        func state(_ id: String, _ status: String, _ summary: String) -> TaskState {
            TaskState(task_id: id, title: nil, status: status, reason: nil, summary: summary, rounds: 6,
                      plan: nil, files_changed: nil, pr_url: nil, updated_at: nil)
        }
        store.states = [project: state(project, "done", "هذا مثال للعرض فقط: وظفت فريق للخريطة."),
                        "\(project)--maps-1": state("\(project)--maps-1", "done", "مثال"),
                        "\(project)--city-1": state("\(project)--city-1", "in_progress", "")]
        store.tasks = [RemoteTask(id: project, text: "صمّم خريطة شارع فلسطين", isTeam: true)]
        store.runs = [
            WorkflowRun(id: 2, name: "AI agent", status: "in_progress", conclusion: nil,
                        created_at: "2026-12-26T07:15:00Z", html_url: "https://github.com", head_branch: nil),
            WorkflowRun(id: 1, name: "AI agent", status: "completed", conclusion: "success",
                        created_at: "2026-12-26T07:00:00Z", html_url: "https://github.com", head_branch: nil)]
        let early = Date(timeIntervalSinceNow: -600)
        store.history = [
            ChatEntry(role: .user, text: "شلونك؟ شتگدر تسوي؟", date: early),
            ChatEntry(role: .assistant, text: "هلا بيك. أجاوبك هنا، وأي **شغل** أرسله للوكيل. هذا مثال للعرض.",
                      date: early.addingTimeInterval(5), model: "gemini-3.5-flash-lite"),
            ChatEntry(role: .user, text: "صمّم خريطة شارع فلسطين", date: early.addingTimeInterval(60), taskID: project)]
    }
}
