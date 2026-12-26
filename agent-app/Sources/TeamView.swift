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

    /// An icon that hints at the part of the game the agent owns.
    static func symbol(for text: String) -> String {
        let value = text.lowercased()
        let table: [(String, [String])] = [
            ("gauge.high", ["physic", "engine", "brake", "فيزياء", "محرك", "فرامل"]),
            ("circle.circle", ["tyre", "tire", "wheel", "إطار", "الإطارات"]),
            ("cpu", ["ai", "opponent", "منافس", "ذكاء"]),
            ("building.2.fill", ["city", "track", "map", "building", "حلبة", "الأعظمية", "مدينة"]),
            ("speaker.wave.3.fill", ["audio", "sound", "music", "voice", "صوت", "موسيقى", "تعليق"]),
            ("cloud.rain.fill", ["weather", "طقس"]),
            ("camera.fill", ["camera", "replay", "كاميرا"]),
            ("checkmark.shield.fill", ["test", "quality", "فحص", "اختبار"])]
        let words = value.split { !$0.isLetter }.map(String.init)
        for (icon, keys) in table
        where keys.contains(where: { key in key.count <= 2 ? words.contains(key) : value.contains(key) }) {
            return icon
        }
        return "wrench.and.screwdriver.fill"
    }

    private func row(_ job: Roster.Job, _ member: Roster.Member?) -> some View {
        Card {
            HStack(spacing: 12) {
                Image(systemName: Self.symbol(for: job.agent + " " + job.title + " " + (member?.name ?? "")))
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
