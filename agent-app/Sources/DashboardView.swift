import SwiftUI

struct Screen<Content: View>: View {
    @EnvironmentObject private var store: Store
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if !store.lastError.isEmpty {
                        Card { Label(store.lastError, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                    }
                    content
                }
                .padding(16)
            }
            .background(Backdrop_View())
            .navigationTitle(title)
            .refreshable { await store.refresh() }
        }
    }
}

/// One segment per task, in the order the phases run.
struct PhaseBar: View {
    @EnvironmentObject private var store: Store
    let jobs: [Roster.Job]

    var body: some View {
        HStack(spacing: jobs.count > 30 ? 1 : 3) {
            ForEach(jobs.sorted { ($0.phase ?? 0) < ($1.phase ?? 0) }) { job in
                Capsule()
                    .fill(Status.color(store.states[job.id]?.status ?? "waiting"))
                    .frame(height: 8)
                    .opacity(store.states[job.id] == nil ? 0.35 : 1)
            }
        }
        .accessibilityLabel("\(jobs.filter { store.states[$0.id]?.status == "done" }.count) من \(jobs.count) مكتملة")
    }
}

struct DashboardView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var theme: Theme
    let openTab: (AppTab) -> Void

    var body: some View {
        Screen(title: "غرفة القيادة") {
            if !store.connected {
                Card(title: "ابدأ من هنا", icon: "key.fill") {
                    Text("اربط التطبيق بحسابك على GitHub حتى تشوف الوكيل وتتحكم بيه.")
                    Button("ربط الحساب") { openTab(.settings) }.buttonStyle(.borderedProminent)
                }
            } else {
                ForEach(theme.cardOrder.filter { !theme.hidden.contains($0.rawValue) }) { card in
                    view(for: card)
                }
            }
        }
    }

    @ViewBuilder
    private func view(for card: DashboardCard) -> some View {
        switch card {
        case .status: hero
        case .quota: quota
        case .team:
            if let team = store.currentTeam {
                Button { openTab(.team) } label: {
                    Card(title: "الفريق الحالي", icon: "person.3.fill") {
                        HStack {
                            stat("\(team.roster.agents.count)", "وكيل")
                            stat("\(team.roster.tasks.count)", "مهمة")
                            stat("\(team.roster.tasks.filter { store.states[$0.id]?.status == "done" }.count)", "مكتملة")
                        }
                        PhaseBar(jobs: team.roster.tasks)
                    }
                }
                .buttonStyle(.plain)
            }
        case .latest:
            if let report = store.latestReport {
                Button { openTab(.chat) } label: {
                    Card(title: "آخر تقرير", icon: "doc.text.fill") {
                        Text(report.text).lineLimit(5).multilineTextAlignment(.leading)
                    }
                }
                .buttonStyle(.plain)
            }
        case .actions:
            if !store.pulls.isEmpty {
                Card(title: "تغييرات تنتظر مراجعتك", icon: "arrow.triangle.pull") {
                    ForEach(store.pulls) { pull in
                        if let url = URL(string: pull.html_url) {
                            Link(destination: url) {
                                Text("#\(pull.number)  \(pull.title)")
                                    .lineLimit(2).multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .font(.subheadline)
                        }
                    }
                }
            }
        }
    }

    private var hero: some View {
        let color: Color = store.isBusy ? .cyan : store.enabled ? .green : .gray
        return Card {
            HStack(spacing: 14) {
                Image(systemName: store.isBusy ? "bolt.fill" : store.enabled ? "flag.checkered" : "pause.fill")
                    .font(.title.bold()).foregroundStyle(color)
                    .symbolEffect(.pulse, isActive: store.isBusy)
                    .frame(width: 62, height: 62)
                    .background(color.opacity(0.16), in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(store.isBusy ? "يشتغل هسه" : store.enabled ? "جاهز وينتظر" : "متوقف")
                        .font(.largeTitle.bold())
                    Text("\(store.config?.approvedModels.count ?? 0) موديل موافق عليه، \(store.agentCount) وكيل موظف")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            Button { openTab(.chat) } label: {
                Label("اطلب من الوكيل", systemImage: "square.and.pencil").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            HStack {
                Button { Task { await store.wake() } } label: {
                    Label("أكمل الشغل", systemImage: "play.fill").frame(maxWidth: .infinity)
                }
                Button { Task { await store.setEnabled(false) } } label: {
                    Label("إيقاف", systemImage: "stop.fill").frame(maxWidth: .infinity)
                }
                .disabled(!store.enabled)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
    }

    @ViewBuilder
    private var quota: some View {
        if let config = store.config, !config.approvedModels.isEmpty {
            Card(title: "استهلاك الوكيل اليوم", icon: "fuelpump.fill") {
                ForEach(buckets(config), id: \.name) { bucket in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(bucket.name).font(.caption.monospaced()).lineLimit(1)
                            Spacer()
                            Text(store.exhausted.contains(bucket.id) ? "خلص" :
                                    bucket.limit > 0 ? "\(bucket.used) من \(bucket.limit)" : "\(bucket.used)")
                                .font(.caption.weight(.semibold))
                        }
                        if bucket.limit > 0 {
                            ProgressView(value: Double(min(bucket.used, bucket.limit)), total: Double(bucket.limit))
                        }
                    }
                }
            }
        }
    }

    private struct Bucket { let id: String; let name: String; let used: Int; let limit: Int }

    private func buckets(_ config: AgentConfig) -> [Bucket] {
        var seen = Set<String>()
        return config.approvedModels.compactMap { item in
            let id = config.bucket(item)
            guard seen.insert(id).inserted else { return nil }
            return Bucket(id: id, name: id, used: store.usage[id] ?? 0, limit: item.rpd ?? 0)
        }
    }

    private func stat(_ value: String, _ name: String) -> some View {
        VStack {
            Text(value).font(.system(size: 30, weight: .bold, design: .rounded))
            Text(name).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}
