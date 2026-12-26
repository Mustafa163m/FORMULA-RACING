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

struct DashboardView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var theme: Theme
    let openTab: (AppTab) -> Void

    var body: some View {
        Screen(title: "وكيل السباق") {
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
        case .status:
            let enabled = store.config?.enabled ?? false
            Card {
                HStack(spacing: 14) {
                    ZStack {
                        Circle().fill((store.isBusy ? Color.cyan : enabled ? .green : .gray).opacity(0.18))
                        Image(systemName: store.isBusy ? "bolt.fill" : enabled ? "checkmark" : "pause.fill")
                            .font(.title2.bold())
                            .foregroundStyle(store.isBusy ? .cyan : enabled ? .green : .gray)
                            .symbolEffect(.pulse, isActive: store.isBusy)
                    }
                    .frame(width: 58, height: 58)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(store.isBusy ? "يشتغل هسه" : enabled ? "جاهز وينتظر" : "متوقف")
                            .font(.title2.bold())
                        Text(store.config?.model ?? "-").font(.footnote.monospaced()).foregroundStyle(.secondary)
                    }
                }
            }
        case .quota:
            if let limit = store.config?.dailyLimit, limit > 0 {
                Card(title: "حصة اليوم المجانية", icon: "fuelpump.fill") {
                    ProgressView(value: Double(min(store.requestsToday, limit)), total: Double(limit))
                    Text("\(store.requestsToday) من \(limit) طلب").font(.title3.weight(.semibold))
                }
            }
        case .team:
            Card(title: "تقدم الفريق", icon: "person.3.fill") {
                if let roster = store.roster, !roster.tasks.isEmpty {
                    HStack {
                        stat("\(roster.agents.count)", "وكيل")
                        stat("\(roster.tasks.count)", "مهمة")
                        stat("\(store.doneCount)", "مكتملة")
                    }
                    ProgressView(value: Double(store.doneCount), total: Double(roster.tasks.count))
                } else {
                    Text("المدير بعده ما وظّف أحد.").foregroundStyle(.secondary)
                }
            }
        case .latest:
            if let reply = store.latestReply, let state = reply.state {
                Button { openTab(.chat) } label: {
                    Card(title: "آخر رد من \(theme.managerName)", icon: "text.bubble.fill") {
                        Text(state.summary?.isEmpty == false ? state.summary! : Status.title(state.status))
                            .lineLimit(4).multilineTextAlignment(.leading)
                    }
                }
                .buttonStyle(.plain)
            }
        case .actions:
            Card(title: "التحكم", icon: "switch.2") {
                HStack {
                    Button { Task { await store.wake() } } label: {
                        Label("أكمل الشغل", systemImage: "play.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    let enabled = store.config?.enabled ?? true
                    Button { Task { await store.setEnabled(!enabled) } } label: {
                        Label(enabled ? "إيقاف" : "تشغيل", systemImage: enabled ? "stop.fill" : "power")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                .controlSize(.large)
                ForEach(store.pulls) { pull in
                    if let url = URL(string: pull.html_url) {
                        Link(destination: url) {
                            Label("راجع التغييرات #\(pull.number)", systemImage: "arrow.triangle.pull")
                        }
                    }
                }
            }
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
