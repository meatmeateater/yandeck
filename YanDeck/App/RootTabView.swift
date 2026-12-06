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
            LibraryHomeView()
                .tabItem {
                    Label("學習集", systemImage: "rectangle.stack.fill")
                }
                .tag(0)

            duePlaceholderTab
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

            settingsPlaceholderTab
                .tabItem {
                    Label("統計與設定", systemImage: "chart.bar.xaxis")
                }
                .tag(3)
        }
        .onOpenURL { url in
            if url.scheme == "yandeck" {
                selectedTab = 1
            }
        }
    }

    private var duePlaceholderTab: some View {
        NavigationStack {
            ContentUnavailableView(
                "今日待複習：\(dueCount) 張",
                systemImage: "sparkles.rectangle.stack",
                description: Text("間隔重複排程將在下一階段完整啟用。")
            )
            .navigationTitle("今日複習")
        }
    }

    private var settingsPlaceholderTab: some View {
        NavigationStack {
            List {
                Section("本機媒體儲存空間") {
                    let bytes = MediaStore.shared.totalStorageBytes()
                    let mb = Double(bytes) / (1024 * 1024)
                    Text(String(format: "目前圖片與音檔占用：%.2f MB", mb))
                }
            }
            .navigationTitle("統計與設定")
        }
    }
}
