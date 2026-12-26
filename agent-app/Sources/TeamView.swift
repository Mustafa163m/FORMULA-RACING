import SwiftUI

/// The team as a timing tower: tasks in the order they run, grouped by phase.
struct TeamView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var theme: Theme
    @State private var search = ""
    @State private var chosen = ""

    private var project: String {
        store.teams[chosen] != nil ? chosen : store.currentTeam?.name ?? ""
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    if let roster = store.teams[project], !roster.tasks.isEmpty {
                        if store.teams.count > 1 {
                            Picker("المشروع", selection: Binding(get: { project }, set: { chosen = $0 })) {
                                ForEach(store.teams.keys.sorted(), id: \.self) { Text($0).tag($0) }
                            }
                        }
                        PhaseBar(jobs: roster.tasks).padding(.bottom, 6)
                        ForEach(phases(roster), id: \.self) { phase in
                            Text("المرحلة \(phase)").font(.headline).padding(.top, 10)
                            ForEach(ordered(roster).filter { ($0.job.phase ?? 0) == phase }) { slot in
                                NavigationLink { JobView(job: slot.job, member: roster.agents[slot.job.agent]) } label: {
                                    row(slot.number, slot.job, roster.agents[slot.job.agent])
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    } else {
                        Card {
                            Image(systemName: "person.3.sequence.fill").font(.largeTitle).foregroundStyle(theme.accent)
                            Text("ماكو فريق بعد").font(.headline)
                            Text("اطلب مهمة كبيرة من المحادثة، والمدير يوظف الوكلاء وتظهر أسماؤهم هنا.")
                                .foregroundStyle(.secondary)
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

    private struct Slot: Identifiable {
        let number: Int
        let job: Roster.Job
        var id: String { job.id }
    }

    /// Numbered in the order the tasks run; searching keeps each task's number.
    private func ordered(_ roster: Roster) -> [Slot] {
        let all = roster.tasks.enumerated().sorted {
            ($0.element.phase ?? 0, $0.offset) < ($1.element.phase ?? 0, $1.offset)
        }
        let numbered = all.enumerated().map { Slot(number: $0.offset + 1, job: $0.element.element) }
        guard !search.isEmpty else { return numbered }
        return numbered.filter {
            $0.job.title.localizedCaseInsensitiveContains(search)
                || (roster.agents[$0.job.agent]?.name ?? "").localizedCaseInsensitiveContains(search)
        }
    }

    private func phases(_ roster: Roster) -> [Int] {
        Set(ordered(roster).map { $0.job.phase ?? 0 }).sorted()
    }

    private func row(_ number: Int, _ job: Roster.Job, _ member: Roster.Member?) -> some View {
        let status = store.states[job.id]?.status ?? "waiting"
        return HStack(spacing: 10) {
            Text("\(number)")
                .font(.system(.title3, design: .rounded).weight(.bold).monospacedDigit())
                .frame(width: 34)
            RoundedRectangle(cornerRadius: 2).fill(Status.color(status)).frame(width: 4, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(member?.name ?? job.agent).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(job.title).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 6)
            Text(Status.title(status)).font(.caption2.weight(.semibold)).foregroundStyle(Status.color(status))
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
        .contentShape(Rectangle())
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
                    if let summary = state.summary, !summary.isEmpty { RichText(summary) }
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
