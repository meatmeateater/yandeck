import SwiftUI
import SwiftData

struct RootTabView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var selectedTab = 0
    @State private var visitedTabs: Set<Int> = [0]
    @State private var dueCount = 0
    @State private var dailySummary: DailyQueueResult?
    @State private var didRunStartup = false

    var body: some View {
        TabView(selection: $selectedTab) {
            LibraryHomeView(selectedTab: $selectedTab, dailySummary: dailySummary)
                .tabItem {
                    Label("學習集", systemImage: "rectangle.stack.fill")
                }
                .tag(0)

            Group {
                if visitedTabs.contains(1) {
                    SmartCoachSessionView(selectedTab: $selectedTab)
                } else {
                    Color.clear
                }
            }
            .tabItem {
                Label("今日複習", systemImage: "clock.arrow.circlepath")
            }
            .badge(dueCount)
            .tag(1)

            Group {
                if visitedTabs.contains(2) {
                    GlobalSearchView()
                } else {
                    Color.clear
                }
            }
            .tabItem {
                Label("搜尋", systemImage: "magnifyingglass")
            }
            .tag(2)

            Group {
                if visitedTabs.contains(3) {
                    StatsAndSettingsView()
                } else {
                    Color.clear
                }
            }
            .tabItem {
                Label("統計與設定", systemImage: "chart.bar.xaxis")
            }
            .tag(3)
        }
        .tint(YanTheme.brandRose)
        .task {
            guard !didRunStartup else { return }
            didRunStartup = true
            await Task.yield()
            StarterDeckSeeder.runStartupTasksIfNeeded(context: modelContext)
            refreshDueBadge()
            try? await Task.sleep(for: .milliseconds(1200))
            guard !Task.isCancelled else { return }
            WidgetSnapshotStore.refreshSnapshot(context: modelContext, notifyUI: false)
        }
        .onChange(of: selectedTab) { _, newTab in
            visitedTabs.insert(newTab)
            refreshDueBadge()
        }
        .onReceive(NotificationCenter.default.publisher(for: .yanDeckDataDidChange)) { _ in
            refreshDueBadge()
        }
        .onOpenURL { url in
            if url.scheme == "yandeck" {
                visitedTabs.insert(1)
                selectedTab = 1
            }
        }
    }

    private func refreshDueBadge() {
        let cards = (try? modelContext.fetch(FetchDescriptor<Flashcard>())) ?? []
        let summary = FSRSEngine.buildDailyQueue(from: cards)
        dailySummary = summary
        let updated = summary.combinedQueue.count
        if updated != dueCount {
            dueCount = updated
        }
    }
}
