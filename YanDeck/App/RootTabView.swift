import SwiftUI
import SwiftData

struct RootTabView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var selectedTab = 0
    @State private var dueCount = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            LibraryHomeView(selectedTab: $selectedTab)
                .tabItem {
                    Label("學習集", systemImage: "rectangle.stack.fill")
                }
                .tag(0)

            SmartCoachSessionView(selectedTab: $selectedTab)
                .tabItem {
                    Label("今日複習", systemImage: "clock.arrow.circlepath")
                }
                .badge(dueCount)
                .tag(1)

            GlobalSearchView()
                .tabItem {
                    Label("搜尋", systemImage: "magnifyingglass")
                }
                .tag(2)

            StatsAndSettingsView()
                .tabItem {
                    Label("統計與設定", systemImage: "chart.bar.xaxis")
                }
                .tag(3)
        }
        .tint(YanTheme.brandRose)
        .onAppear {
            refreshDueBadge()
        }
        .onChange(of: selectedTab) { _, _ in
            refreshDueBadge()
        }
        .onReceive(NotificationCenter.default.publisher(for: .yanDeckDataDidChange)) { _ in
            refreshDueBadge()
        }
        .onOpenURL { url in
            if url.scheme == "yandeck" {
                selectedTab = 1
            }
        }
    }

    private func refreshDueBadge() {
        let cards = (try? modelContext.fetch(FetchDescriptor<Flashcard>())) ?? []
        let updated = FSRSEngine.buildDailyQueue(from: cards).combinedQueue.count
        if updated != dueCount {
            dueCount = updated
        }
    }
}
