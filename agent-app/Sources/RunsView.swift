import SwiftUI

struct RunsView: View {
    @EnvironmentObject private var store: Store

    var body: some View {
        Screen(title: "التشغيلات") {
            if store.runs.isEmpty {
                Card { Text("ماكو تشغيلات للعرض.").foregroundStyle(.secondary) }
            }
            ForEach(store.runs) { run in
                Card {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(run.name ?? "run").font(.headline)
                            Text(date(run.created_at)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        StatusPill(status: run.shown)
                    }
                    HStack {
                        if let url = URL(string: run.html_url) { Link("السجل", destination: url) }
                        Spacer()
                        if run.status != "completed" {
                            Button("إلغاء", role: .destructive) { Task { await store.cancel(run) } }
                        }
                    }
                    .font(.footnote.weight(.semibold))
                }
            }
        }
    }

    private func date(_ text: String) -> String {
        guard let value = ISO8601DateFormatter().date(from: text) else { return text }
        return value.formatted(date: .abbreviated, time: .shortened)
    }
}
