import SwiftUI

enum DashboardCard: String, CaseIterable, Identifiable {
    case status, quota, team, latest, actions
    var id: String { rawValue }
    var title: String {
        switch self {
        case .status: return "حالة الوكيل"
        case .quota: return "استهلاك اليوم"
        case .team: return "الفريق الحالي"
        case .latest: return "آخر تقرير"
        case .actions: return "تغييرات للمراجعة"
        }
    }
}

enum Accent: String, CaseIterable, Identifiable {
    case red, orange, green, cyan, blue, purple
    var id: String { rawValue }
    var color: Color {
        switch self {
        case .red: return Color(red: 0.95, green: 0.18, blue: 0.20)
        case .orange: return .orange
        case .green: return Color(red: 0.10, green: 0.75, blue: 0.45)
        case .cyan: return .cyan
        case .blue: return .blue
        case .purple: return .purple
        }
    }
}

enum Backdrop: String, CaseIterable, Identifiable {
    case glow, carbon, plain
    var id: String { rawValue }
    var title: String { self == .glow ? "توهج" : self == .carbon ? "كاربون" : "سادة" }
}

/// Everything the owner can change about the look, saved on the phone.
final class Theme: ObservableObject {
    private let defaults = UserDefaults.standard

    @Published var accentName: Accent { didSet { defaults.set(accentName.rawValue, forKey: "accent") } }
    @Published var appearance: String { didSet { defaults.set(appearance, forKey: "appearance") } }
    @Published var backdrop: Backdrop { didSet { defaults.set(backdrop.rawValue, forKey: "backdrop") } }
    @Published var corner: Double { didSet { defaults.set(corner, forKey: "corner") } }
    @Published var managerName: String { didSet { defaults.set(managerName, forKey: "managerName") } }
    @Published var cardOrder: [DashboardCard] { didSet { defaults.set(cardOrder.map(\.rawValue), forKey: "cardOrder") } }
    @Published var hidden: Set<String> { didSet { defaults.set(Array(hidden), forKey: "hiddenCards") } }

    init() {
        accentName = Accent(rawValue: defaults.string(forKey: "accent") ?? "") ?? .red
        appearance = defaults.string(forKey: "appearance") ?? "dark"
        backdrop = Backdrop(rawValue: defaults.string(forKey: "backdrop") ?? "") ?? .glow
        corner = defaults.object(forKey: "corner") as? Double ?? 22
        managerName = defaults.string(forKey: "managerName") ?? "المدير"
        let saved = (defaults.stringArray(forKey: "cardOrder") ?? []).compactMap(DashboardCard.init(rawValue:))
        cardOrder = saved + DashboardCard.allCases.filter { !saved.contains($0) }
        hidden = Set(defaults.stringArray(forKey: "hiddenCards") ?? [])
    }

    var accent: Color { accentName.color }
    var scheme: ColorScheme? { appearance == "dark" ? .dark : appearance == "light" ? .light : nil }
}

struct Backdrop_View: View {
    @EnvironmentObject private var theme: Theme
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            (scheme == .dark ? Color(red: 0.04, green: 0.045, blue: 0.06) : Color(.systemGroupedBackground))
            switch theme.backdrop {
            case .glow:
                RadialGradient(colors: [theme.accent.opacity(0.35), .clear], center: .topTrailing,
                               startRadius: 10, endRadius: 460)
                RadialGradient(colors: [theme.accent.opacity(0.14), .clear], center: .bottomLeading,
                               startRadius: 10, endRadius: 420)
            case .carbon:
                Canvas { context, size in
                    for x in stride(from: -size.height, to: size.width, by: 9) {
                        var line = Path()
                        line.move(to: CGPoint(x: x, y: 0))
                        line.addLine(to: CGPoint(x: x + size.height, y: size.height))
                        context.stroke(line, with: .color(.gray.opacity(0.09)), lineWidth: 3)
                    }
                }
            case .plain:
                Color.clear
            }
        }
        .ignoresSafeArea()
    }
}

struct Card<Content: View>: View {
    @EnvironmentObject private var theme: Theme
    var title: String? = nil
    var icon: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                Label(title, systemImage: icon ?? "circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: theme.corner, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: theme.corner, style: .continuous)
            .strokeBorder(.white.opacity(0.08)))
    }
}

struct StatusPill: View {
    let status: String
    var body: some View {
        Text(Status.title(status))
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(Status.color(status).opacity(0.18), in: Capsule())
            .foregroundStyle(Status.color(status))
    }
}

enum Status {
    static func title(_ value: String) -> String {
        let names = ["done": "مكتملة", "done_unverified": "بدون فحص", "blocked": "متوقفة", "failed": "فشلت",
                     "paused_rounds": "تُستأنف", "paused_time": "تُستأنف", "paused_tokens": "تُستأنف",
                     "stopped_limit": "وصلت الحد", "waiting_quota": "تنتظر الحصة",
                     "waiting_approval": "تنتظر موافقة", "provider_error": "خطأ المزود", "error": "خطأ",
                     "conflict": "تعارض", "retry_conflict": "تُعاد", "partial": "خلصت بنواقص", "waiting": "بالطابور", "in_progress": "تعمل", "queued": "بالانتظار",
                     "completed": "انتهى", "success": "نجح", "failure": "فشل", "cancelled": "أُلغي",
                     "skipped": "تخطى", "pending": "بالانتظار"]
        return names[value] ?? value
    }

    /// The agent will not come back to a task with one of these.
    static func isFinal(_ value: String) -> Bool {
        ["done", "done_unverified", "failed", "blocked", "stopped_limit", "conflict"].contains(value)
    }

    static func color(_ value: String) -> Color {
        switch value {
        case "done", "success": return .green
        case "failed", "failure", "error", "provider_error", "conflict", "blocked": return .red
        case "in_progress": return .cyan
        case "waiting", "queued", "pending", "cancelled", "skipped": return .gray
        default: return .orange
        }
    }
}
