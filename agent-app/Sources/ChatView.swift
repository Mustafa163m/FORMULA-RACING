import SwiftUI

struct ChatView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var theme: Theme
    @State private var draft = ""
    @State private var big = false
    @FocusState private var typing: Bool

    private let ideas = ["افحص فيزياء السيارة واقترح تحسينات", "شنو أنجز الفريق لحد الآن؟",
                         "حسّن ذكاء المنافسين بالتجاوز"]

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        if store.messages.isEmpty { welcome }
                        ForEach(store.messages) { message in
                            mine(message)
                            reply(message).id(message.id)
                        }
                    }
                    .padding(16)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: store.messages.count) { _, _ in
                    withAnimation { proxy.scrollTo(store.messages.last?.id, anchor: .bottom) }
                }
            }
            .background(Backdrop_View())
            .safeAreaInset(edge: .bottom) { composer }
            .navigationTitle(theme.managerName)
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var welcome: some View {
        Card {
            Image(systemName: "flag.checkered.2.crossed").font(.largeTitle).foregroundStyle(theme.accent)
            Text("اكتب طلبك، والوكيل ينفذه على GitHub.").font(.headline)
            Text("الرد يوصل بعد دقايق، مو فوراً. تگدر تسد التطبيق وترجع.")
                .font(.footnote).foregroundStyle(.secondary)
            ForEach(ideas, id: \.self) { idea in
                Button(idea) { draft = idea; typing = true }.buttonStyle(.bordered)
            }
        }
    }

    private func mine(_ message: ChatMessage) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(message.text).textSelection(.enabled)
                if let date = message.date {
                    Text(date, style: .time).font(.caption2).opacity(0.75)
                }
            }
            .padding(14)
            .background(theme.accent.gradient, in: RoundedRectangle(cornerRadius: theme.corner))
            .foregroundStyle(.white)
            Spacer(minLength: 40)
        }
    }

    private func reply(_ message: ChatMessage) -> some View {
        HStack {
            Spacer(minLength: 24)
            VStack(alignment: .leading, spacing: 8) {
                if let state = message.state {
                    StatusPill(status: state.status)
                    if let summary = state.summary, !summary.isEmpty {
                        Text(summary).textSelection(.enabled)
                    }
                    if let reason = state.reason, !reason.isEmpty {
                        Text(reason).font(.footnote).foregroundStyle(.orange).lineLimit(6)
                    }
                    if let files = state.files_changed, !files.isEmpty {
                        Text("الملفات المعدلة: \(files.count)").font(.caption).foregroundStyle(.secondary)
                    }
                    if let link = state.pr_url, let url = URL(string: link) {
                        Link("فتح التغييرات", destination: url).font(.footnote.weight(.semibold))
                    }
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

    private var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
        Toggle(isOn: $big) { Label("مهمة كبيرة: قسّمها على وكلاء", systemImage: "person.3.fill") }
            .toggleStyle(.button).font(.footnote)
        HStack(alignment: .bottom, spacing: 10) {
            TextField("اكتب للوكيل…", text: $draft, axis: .vertical)
                .lineLimit(1...6)
                .focused($typing)
                .padding(.horizontal, 16).padding(.vertical, 11)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22))
            Button {
                let text = draft
                Task { if await store.send(text, big: big) { draft = ""; big = false; typing = false } }
            } label: {
                if store.sending { ProgressView() } else {
                    Image(systemName: "arrow.up.circle.fill").font(.system(size: 36))
                }
            }
            .disabled(!store.connected || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(.bar)
    }
}
