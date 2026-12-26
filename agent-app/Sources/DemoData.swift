import Foundation

/// Sample data, used only when the app is started with "-demo YES" (screenshots).
enum DemoData {
    @MainActor
    static func fill(_ store: Store) {
        store.config = AgentConfig(enabled: true, provider: "openrouter", approved: "demo",
                                   providers: ["openrouter": .init(model: "openrouter/free", max_requests_per_day: 50)])
        // Sample values only.
        store.requestsToday = 18
        let members = ["physics": Roster.Member(name: "وكيل الفيزياء", mission: "فيزياء السيارة والإطارات"),
                       "ai": Roster.Member(name: "وكيل المنافسين", mission: "ذكاء المنافسين والتجاوز"),
                       "city": Roster.Member(name: "وكيل الأعظمية", mission: "حلبة الأعظمية ومبانيها")]
        store.roster = Roster(agents: members, tasks: [
            .init(id: "team--physics-1", agent: "physics", title: "حرارة الإطارات", body: "مثال"),
            .init(id: "team--ai-1", agent: "ai", title: "التجاوز بالمنعطفات", body: "مثال"),
            .init(id: "team--city-1", agent: "city", title: "أعمدة الإنارة", body: "مثال")])
        let done = TaskState(task_id: "team--physics-1", title: nil, status: "done", reason: nil,
                             summary: "هذا رد تجريبي للعرض فقط.", rounds: 9, tokens: nil, plan: nil,
                             files_changed: ["game/scripts/car.gd"], pr_url: nil, updated_at: nil)
        store.states = [done.task_id: done]
        store.runs = [
            WorkflowRun(id: 2, name: "AI agent", status: "in_progress", conclusion: nil,
                        created_at: "2026-12-26T07:15:00Z", html_url: "https://github.com", head_branch: nil),
            WorkflowRun(id: 1, name: "AI agent", status: "completed", conclusion: "success",
                        created_at: "2026-12-26T07:00:00Z", html_url: "https://github.com", head_branch: nil)]
        store.messages = [ChatMessage(id: "msg-20261226-070000", text: "افحص فيزياء السيارة", state: done),
                          ChatMessage(id: "msg-20261226-071500", text: "حسّن ذكاء المنافسين", state: nil)]
    }
}
