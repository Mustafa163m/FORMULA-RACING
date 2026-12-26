import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var theme: Theme
    @State private var token = ""

    private let tokenPage = URL(string: "https://github.com/settings/personal-access-tokens/new")!

    var body: some View {
        NavigationStack {
            Form {
                account
                Section {
                    NavigationLink("الذكاء الاصطناعي والمفاتيح") { ProvidersView() }
                }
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
                    TextField("اسم المساعد", text: $theme.managerName)
                }
                Section {
                    NavigationLink("ترتيب وإظهار بطاقات الرئيسية") { CardsEditor() }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Backdrop_View())
            .navigationTitle("الإعدادات")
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
