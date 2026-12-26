import SwiftUI

struct TeamView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var theme: Theme
    @State private var search = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 12) {
                    if let roster = store.roster, !roster.tasks.isEmpty {
                        ForEach(filtered(roster), id: \.id) { job in
                            NavigationLink { JobView(job: job, member: roster.agents[job.agent]) } label: {
                                row(job, roster.agents[job.agent])
                            }
                            .buttonStyle(.plain)
                        }
                    } else {
                        Card {
                            Image(systemName: "person.3.sequence.fill").font(.largeTitle).foregroundStyle(theme.accent)
                            Text("ماكو فريق بعد").font(.headline)
                            Text("المدير يوظف الوكلاء بأول تشغيل، وتظهر أسماؤهم هنا.").foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(16)
            }
            .background(Backdrop_View())
            .navigationTitle("الفريق")
            .searchable(text: $search, prompt: "دوّر على وكيل أو مهمة")
            .refreshable { await store.refresh() }
        }
    }

    private func filtered(_ roster: Roster) -> [Roster.Job] {
        guard !search.isEmpty else { return roster.tasks }
        return roster.tasks.filter {
            $0.title.localizedCaseInsensitiveContains(search)
                || (roster.agents[$0.agent]?.name ?? "").localizedCaseInsensitiveContains(search)
        }
    }

    private func row(_ job: Roster.Job, _ member: Roster.Member?) -> some View {
        Card {
            HStack(spacing: 12) {
                Text(String((member?.name ?? job.agent).prefix(1)).uppercased())
                    .font(.title3.bold()).foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(theme.accent.gradient, in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(member?.name ?? job.agent).font(.headline)
                    Text(job.title).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer()
                StatusPill(status: store.states[job.id]?.status ?? "waiting")
            }
        }
    }
}

struct JobView: View {
    @EnvironmentObject private var store: Store
    let job: Roster.Job
    let member: Roster.Member?

    var body: some View {
        Screen(title: member?.name ?? job.agent) {
            Card(title: "اختصاصه", icon: "target") { Text(member?.mission ?? "-") }
            Card(title: "المهمة", icon: "list.clipboard.fill") {
                Text(job.title).font(.headline)
                Text(job.body).textSelection(.enabled)
            }
            if let state = store.states[job.id] {
                Card(title: "النتيجة", icon: "checkmark.seal.fill") {
                    StatusPill(status: state.status)
                    if let summary = state.summary, !summary.isEmpty { Text(summary) }
                    if let reason = state.reason, !reason.isEmpty { Text(reason).foregroundStyle(.orange) }
                    ForEach(Array((state.plan ?? []).enumerated()), id: \.offset) { _, step in
                        Label(step.text, systemImage: step.done == true ? "checkmark.circle.fill" : "circle")
                            .font(.footnote)
                    }
                    ForEach(state.files_changed ?? [], id: \.self) { Text($0).font(.caption.monospaced()) }
                }
            }
        }
    }
}
