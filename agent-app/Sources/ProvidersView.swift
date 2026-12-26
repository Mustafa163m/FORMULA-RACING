import SwiftUI

/// Keys for the app's own AI and the owner's approval of which models may be used.
struct ProvidersView: View {
    @EnvironmentObject private var store: Store
    @State private var drafts: [String: String] = [:]
    @State private var asking: ProviderInfo?

    var body: some View {
        Form {
            Section {
                Text("المفتاح اللي تحطه هنا يخص الذكاء الداخلي للتطبيق، وينحفظ بسلسلة مفاتيح هذا الموبايل فقط. الوكيل على GitHub يحتاج نفس المفتاح بأسرار المستودع.")
                    .font(.footnote)
                Link("فتح أسرار المستودع", destination: URL(string: "https://github.com/\(GitHubClient.repository)/settings/secrets/actions")!)
            }
            ForEach(ProviderInfo.all) { info in section(info) }
        }
        .navigationTitle("الذكاء الاصطناعي")
        .alert("موافقة على \(asking?.name ?? "")", isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }),
               presenting: asking) { info in
            Button("أوافق") { Task { await store.setApproval(info.id, approved: true) } }
            Button("إلغاء", role: .cancel) {}
        } message: { info in
            let models = store.config?.models(of: info.id).map(\.model).joined(separator: "\n") ?? ""
            Text("الموديلات:\n\(models)\n\nالحدود: \(info.limits)\nالكلفة المسجلة: صفر دولار. لا تضيف بطاقة دفع.\n\(info.privacy)")
        }
    }

    private func section(_ info: ProviderInfo) -> some View {
        let saved = !(store.keys[info.id] ?? "").isEmpty
        let models = store.config?.models(of: info.id) ?? []
        let approved = models.filter { store.config?.isApproved($0) == true }
        return Section {
            if saved {
                Label("المفتاح محفوظ", systemImage: "key.fill").foregroundStyle(.green)
                Button("حذف المفتاح", role: .destructive) { store.setKey("", for: info.id) }
            } else {
                SecureField("مفتاح \(info.name)", text: Binding(
                    get: { drafts[info.id] ?? "" }, set: { drafts[info.id] = $0 }))
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .environment(\.layoutDirection, .leftToRight)
                Button("حفظ المفتاح") {
                    store.setKey(drafts[info.id] ?? "", for: info.id)
                    drafts[info.id] = ""
                    if approved.isEmpty && !models.isEmpty { asking = info }
                }
                .disabled((drafts[info.id] ?? "").isEmpty)
                if let url = URL(string: info.keyPage) { Link("أخذ مفتاح مجاني", destination: url) }
            }
            LabeledContent("الموديلات الموافق عليها", value: "\(approved.count) من \(models.count)")
            if approved.count < models.count {
                Button("موافقة على كل الموديلات") { asking = info }
            }
            if !approved.isEmpty {
                Button("سحب الموافقة", role: .destructive) { Task { await store.setApproval(info.id, approved: false) } }
            }
            LabeledContent("اسم السر في GitHub") {
                Text(info.secretName).font(.caption.monospaced()).textSelection(.enabled)
            }
        } header: {
            Text(info.name)
        } footer: {
            Text("\(info.limits) \(info.privacy)")
        }
    }
}
