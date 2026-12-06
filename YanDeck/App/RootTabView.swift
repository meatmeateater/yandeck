import SwiftUI
import SwiftData

struct RootTabView: View {
    @Query private var flashcards: [Flashcard]
    @State private var selectedTab = 0

    private var dueCount: Int {
        let now = Date()
        return flashcards.filter { $0.nextReviewAt <= now }.count
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            LibraryHomeView(selectedTab: $selectedTab)
                .tabItem {
                    Label("學習集", systemImage: "rectangle.stack.fill")
                }
                .tag(0)

            SRSReviewView()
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
        .onOpenURL { url in
            if url.scheme == "yandeck" {
                selectedTab = 1
            }
        }
    }
}
