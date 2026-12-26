import SwiftUI

@main
struct FormulaAgentApp: App {
    @StateObject private var store = Store()
    @StateObject private var theme = Theme()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(theme)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar"))
                .preferredColorScheme(theme.scheme)
                .tint(theme.accent)
        }
        .onChange(of: phase) { _, value in
            if value == .active { Task { await store.refresh() } }
        }
    }
}

enum AppTab: String, CaseIterable {
    case home, chat, team, runs, settings
}

struct RootView: View {
    @EnvironmentObject private var store: Store
    @State private var tab = AppTab(rawValue: UserDefaults.standard.string(forKey: "tab") ?? "") ?? .home

    var body: some View {
        TabView(selection: $tab) {
            DashboardView(openTab: { tab = $0 })
                .tabItem { Label("الرئيسية", systemImage: "gauge.with.dots.needle.67percent") }.tag(AppTab.home)
            ChatView()
                .tabItem { Label("المحادثة", systemImage: "bubble.left.and.bubble.right.fill") }.tag(AppTab.chat)
            TeamView()
                .tabItem { Label("الفريق", systemImage: "person.3.fill") }.tag(AppTab.team)
            RunsView()
                .tabItem { Label("التشغيلات", systemImage: "bolt.fill") }.tag(AppTab.runs)
            SettingsView()
                .tabItem { Label("الإعدادات", systemImage: "slider.horizontal.3") }.tag(AppTab.settings)
        }
        .task {
            // Poll only while the app is open; iOS suspends it in the background.
            while !Task.isCancelled {
                await store.refresh()
                try? await Task.sleep(for: .seconds(store.isBusy ? 25 : 60))
            }
        }
    }
}
