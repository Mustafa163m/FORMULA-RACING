import SwiftUI

struct ChatView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var theme: Theme
    @State private var draft = ""
    @State private var mode = SendMode.auto
    @State private var big = false
    @State private var confirmClear = false
    @FocusState private var typing: Bool

    private let ideas = ["شنو أنجز الوكيل لحد الآن؟",
                         "صمّم خريطة لشارع فلسطين من الخرائط الحقيقية",
                         "افحص فيزياء السيارة واقترح تحسينات"]

    /// This phone's conversation plus tasks that were sent before or from elsewhere.
    private var timeline: [ChatEntry] {
        let known = Set(store.history.filter { $0.role == .user }.compactMap(\.taskID))
        let others = store.tasks.filter { !known.contains($0.id) }.map {
            ChatEntry(id: $0.id, role: .user, text: $0.text, date: $0.date, taskID: $0.id)
        }
        return (store.history + others).sorted { $0.date < $1.date }
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 14) {
                        if timeline.isEmpty { welcome }
                        ForEach(timeline) { entry in row(entry).id(entry.id) }
                        if store.thinking {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text("يفكر…").foregroundStyle(.secondary)
                                Spacer()
                            }
                        }
                        Color.clear.frame(height: 1).id("end")
                    }
                    .padding(16)
                }
                .defaultScrollAnchor(.bottom)
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: store.history.count) { _, _ in
                    withAnimation { proxy.scrollTo("end", anchor: .bottom) }
                }
            }
            .background(Backdrop_View())
            .safeAreaInset(edge: .bottom) { composer }
            .navigationTitle(theme.managerName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button { confirmClear = true } label: { Image(systemName: "trash") }
                    .disabled(store.history.isEmpty)
            }
            .confirmationDialog("مسح المحادثة من هذا الموبايل؟", isPresented: $confirmClear) {
                Button("مسح", role: .destructive) { store.clearHistory() }
            }
        }
    }

    private var welcome: some View {
        Card {
            Text("شتريد نسوي؟").font(.title2.bold())
            Text("السؤال العادي يجاوبك عليه الذكاء بالتطبيق فوراً. والشغل يروح للوكيل على GitHub وياخذ وقت.")
                .font(.footnote).foregroundStyle(.secondary)
            ForEach(ideas, id: \.self) { idea in
                Button { draft = idea; typing = true } label: {
                    Text(idea).frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    @ViewBuilder
    private func row(_ entry: ChatEntry) -> some View {
        switch entry.role {
        case .user:
            VStack(spacing: 8) {
                HStack {
                    Text(entry.text).textSelection(.enabled)
                        .padding(14)
                        .background(theme.accent.gradient, in: RoundedRectangle(cornerRadius: theme.corner))
                        .foregroundStyle(.white)
                    Spacer(minLength: 40)
                }
                if let id = entry.taskID { TaskCard(taskID: id) }
            }
        case .assistant:
            bubble {
                RichText(entry.text)
                if let model = entry.model { modelLine(model) }
            }
        case .report:
            Card(title: "تقرير المهمة", icon: "doc.text.fill") {
                RichText(entry.text)
                if let id = entry.taskID, let link = store.states[id]?.pr_url, let url = URL(string: link) {
                    Link("راجع التغييرات", destination: url).font(.footnote.weight(.semibold))
                }
                if let model = entry.model { modelLine(model) }
            }
        case .note:
            bubble {
                Label(entry.text, systemImage: "info.circle").font(.footnote).foregroundStyle(.orange)
                if entry.pending != nil {
                    Button("أرسلها للوكيل") { Task { await store.forward(entry) } }
                        .buttonStyle(.bordered).font(.footnote)
                }
            }
        }
    }

    private func modelLine(_ model: String) -> some View {
        Text(model).font(.caption2.monospaced()).foregroundStyle(.tertiary)
    }

    private func bubble<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        HStack {
            Spacer(minLength: 24)
            VStack(alignment: .leading, spacing: 8, content: content)
                .padding(14)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: theme.corner))
        }
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Picker("الوجهة", selection: $mode) {
                    ForEach(SendMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle(isOn: $big) { Image(systemName: "person.3.fill") }
                    .toggleStyle(.button)
                    .accessibilityLabel("مهمة كبيرة: قسّمها على وكلاء")
                    .disabled(mode == .chat)
            }
            HStack(alignment: .bottom, spacing: 10) {
                TextField("اكتب هنا…", text: $draft, axis: .vertical)
                    .lineLimit(1...6)
                    .focused($typing)
                    .padding(.horizontal, 16).padding(.vertical, 11)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22))
                Button {
                    let text = draft
                    let team = big
                    draft = ""; big = false; typing = false
                    Task { _ = await store.submit(text, mode: mode, big: team) }
                } label: {
                    if store.sending || store.thinking { ProgressView() } else {
                        Image(systemName: "arrow.up.circle.fill").font(.system(size: 36))
                    }
                }
                .accessibilityLabel("إرسال")
                .disabled(!store.connected || store.sending || store.thinking
                          || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(.bar)
    }
}

/// What happened to one request that went to the agent.
struct TaskCard: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var theme: Theme
    let taskID: String

    var body: some View {
        HStack {
            Spacer(minLength: 24)
            VStack(alignment: .leading, spacing: 8) {
                if let state = store.states[taskID] {
                    StatusPill(status: store.status(of: taskID))
                    if let team = store.teams[taskID] {
                        PhaseBar(jobs: team.tasks)
                        Text("\(team.agents.count) وكيل، \(team.tasks.filter { store.states[$0.id]?.status == "done" }.count) من \(team.tasks.count) مهمة")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if let summary = state.summary, !summary.isEmpty {
                        RichText(summary)
                    }
                    if let reason = state.reason, !reason.isEmpty, state.status != "done" {
                        Text(reason).font(.footnote).foregroundStyle(.orange).lineLimit(6)
                    }
                    if let link = state.pr_url, let url = URL(string: link) {
                        Link("راجع التغييرات", destination: url).font(.footnote.weight(.semibold))
                    }
                } else if !store.enabled {
                    Text("الطلب محفوظ، لكن الوكيل متوقف.").font(.footnote).foregroundStyle(.secondary)
                    Button("شغّل الوكيل") { Task { await store.setEnabled(true) } }
                        .buttonStyle(.borderedProminent)
                } else {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text(store.isBusy ? "الوكيل يشتغل…" : "بالطابور").foregroundStyle(.secondary)
                    }
                }
            }
            .padding(14)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: theme.corner))
        }
    }
}

/// Text from a model, with bold, code and links shown properly.
struct RichText: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        Group {
            if let value = try? AttributedString(markdown: text, options: options) {
                Text(value)
            } else {
                Text(text)
            }
        }
        .textSelection(.enabled)
    }
}
