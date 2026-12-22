import SwiftUI
import SwiftData

@main
struct YanDeckApp: App {
    let modelContainer: ModelContainer

    init() {
        let schema = Schema([
            Folder.self,
            Tag.self,
            StudySet.self,
            Flashcard.self,
            StudySession.self
        ])
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: false
        )
        do {
            self.modelContainer = try ModelContainer(for: schema, configurations: [configuration])
            StarterDeckSeeder.seedIfNeeded(context: modelContainer.mainContext)
            StarterDeckSeeder.upgradeStarterVisualsIfNeeded(context: modelContainer.mainContext)
            StarterDeckSeeder.upgradePaletteIfNeeded(context: modelContainer.mainContext)
            StarterDeckSeeder.seedBuiltInTOEICDecksIfNeeded(context: modelContainer.mainContext)
            WidgetSnapshotStore.refreshSnapshot(context: modelContainer.mainContext)
        } catch {
            fatalError("無法初始化 YanDeck SwiftData 容器：\(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
        }
        .modelContainer(modelContainer)
    }
}
