import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var theme: Theme
    @State private var token = ""
    @State private var choice = ""

    private let tokenPage = URL(string: "https://github.com/settings/personal-access-tokens/new")!

    var body: some View {
        NavigationStack {
            Form {
                account
                Section("الشكل") {
                    HStack {
                        ForEach(Accent.allCases) { accent in
                            Circle().fill(accent.color)
                                .frame(height: 34)
                                .overlay { if theme.accentName == accent { Image(systemName: "checkmark").foregroundStyle(.white).bold() } }
                                .onTapGesture { theme.accentName = accent }
                        }
                    }
                    Picker("المظهر", selection: $theme.appearance) {
                        Text("داكن").tag("dark"); Text("فاتح").tag("light"); Text("حسب الجهاز").tag("system")
                    }
                    Picker("الخلفية", selection: $theme.backdrop) {
                        ForEach(Backdrop.allCases) { Text($0.title).tag($0) }
                    }
                    VStack(alignment: .leading) {
                        Text("استدارة البطاقات")
                        Slider(value: $theme.corner, in: 6...32)
                    }
                    TextField("اسم المدير", text: $theme.managerName)
                }
                Section {
                    NavigationLink("ترتيب وإظهار بطاقات الرئيسية") { CardsEditor() }
                }
                if let config = store.config {
                    Section("النموذج") {
                        LabeledContent("المزود", value: config.provider)
                        LabeledContent("النموذج", value: config.model)
                        LabeledContent("الموافقة", value: (config.approved ?? "").isEmpty ? "لا" : "نعم")
                        ForEach(config.freeProviders.filter { $0 != config.provider }, id: \.self) { name in
                            Button("استخدم \(config.providers[name]?.model ?? name)") { choice = name }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Backdrop_View())
            .navigationTitle("الإعدادات")
            .alert("موافقة على نموذج", isPresented: Binding(get: { !choice.isEmpty }, set: { if !$0 { choice = "" } })) {
                Button("أوافق") { let name = choice; Task { await store.approve(name) } }
                Button("إلغاء", role: .cancel) {}
            } message: {
                let settings = store.config?.providers[choice]
                Text("\(settings?.model ?? choice)\nالسعر المسجل: صفر دولار\nالحد: \(settings?.max_requests_per_day ?? 0) طلب باليوم")
            }
        }
    }

    @ViewBuilder
    private var account: some View {
        Section {
            if store.connected {
                Label("مربوط بـ \(GitHubClient.repository)", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                Button("فصل الحساب", role: .destructive) { store.disconnect() }
            } else {
                SecureField("رمز GitHub (github_pat_…)", text: $token)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .environment(\.layoutDirection, .leftToRight)
                Button("ربط") { Task { await store.connect(token); token = "" } }
                    .disabled(token.isEmpty)
                Link("إنشاء رمز جديد", destination: tokenPage)
            }
        } header: {
            Text("حساب GitHub")
        } footer: {
            Text("أنشئ رمزاً دقيق الصلاحيات (fine-grained) لمستودع FORMULA-RACING فقط: Contents و Actions قراءة وكتابة، و Pull requests قراءة. ينحفظ بسلسلة مفاتيح هذا الجهاز فقط. لا ترسله لأي محادثة.")
        }
    }
}

struct CardsEditor: View {
    @EnvironmentObject private var theme: Theme

    var body: some View {
        List {
            ForEach(theme.cardOrder) { card in
                Toggle(card.title, isOn: Binding(
                    get: { !theme.hidden.contains(card.rawValue) },
                    set: { shown in
                        if shown { theme.hidden.remove(card.rawValue) } else { theme.hidden.insert(card.rawValue) }
                    }))
            }
            .onMove { theme.cardOrder.move(fromOffsets: $0, toOffset: $1) }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("البطاقات")
    }
}
