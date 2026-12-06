import SwiftUI
import SwiftData
import Charts
import UniformTypeIdentifiers

struct StatsAndSettingsView: View {
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \StudySession.studiedAt, order: .reverse) private var sessions: [StudySession]
    @Query private var flashcards: [Flashcard]
    @Query private var studySets: [StudySet]

    @State private var reminderEnabled = UserDefaults.standard.bool(forKey: NotificationService.reminderEnabledKey)
    @State private var reminderTime: Date = {
        let h = UserDefaults.standard.object(forKey: NotificationService.reminderHourKey) as? Int ?? 20
        let m = UserDefaults.standard.object(forKey: NotificationService.reminderMinuteKey) as? Int ?? 30
        return Calendar.current.date(bySettingHour: h, minute: m, second: 0, of: Date()) ?? Date()
    }()
    @State private var notificationStatusMessage: String?

    @State private var byokEndpoint = UserDefaults.standard.string(forKey: OptionalEndpointCardGenerator.endpointKey) ?? ""
    @State private var byokKey = UserDefaults.standard.string(forKey: OptionalEndpointCardGenerator.apiKeyStorageKey) ?? ""
    @State private var byokModel = UserDefaults.standard.string(forKey: OptionalEndpointCardGenerator.modelStorageKey) ?? "gpt-4o-mini"

    @State private var showPackageImporter = false
    @State private var showBatchImport = false
    @State private var showBYOKConfig = false
    @State private var byokSavedBanner = false
    @State private var importAlertMessage: String?
    @State private var cleanedBytesText: String?

    private var streakSummary: StreakSummary {
        StreakCalculator.calculate(sessions: sessions.map(SessionSnapshot.init))
    }

    private var masteryStats: [(label: String, count: Int, color: Color)] {
        let unlearned = flashcards.filter { $0.mastery == .unlearned }.count
        let learning = flashcards.filter { $0.mastery == .learning }.count
        let mastered = flashcards.filter { $0.mastery == .mastered }.count
        return [
            ("未學", unlearned, YanTheme.mutedInk.opacity(0.65)),
            ("學習中", learning, YanTheme.apricotWarm),
            ("已熟記", mastered, YanTheme.berrySuccess)
        ]
    }

    var body: some View {
        NavigationStack {
            List {
                streakHeroSection
                weeklyChartSection
                masterySection
                reminderSection
                backupAndSyncSection
                optionalAISection
                storageSection
            }
            .yanPageBackground()
            .navigationTitle("統計與設定")
            .fileImporter(
                isPresented: $showPackageImporter,
                allowedContentTypes: [.yanDeckPackage, .data],
                allowsMultipleSelection: false
            ) { result in
                handleImportPackage(result)
            }
            .sheet(isPresented: $showBatchImport) {
                BatchImportSheet(targetStudySet: nil)
            }
            .alert("匯入結果", isPresented: Binding(
                get: { importAlertMessage != nil },
                set: { if !$0 { importAlertMessage = nil } }
            )) {
                Button("確定", role: .cancel) {}
            } message: {
                Text(importAlertMessage ?? "")
            }
        }
    }

    private var streakHeroSection: some View {
        Section("學習連續打卡與總覽") {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                statTile(title: "目前連續天數", value: "\(streakSummary.currentStreakDays) 天", icon: "flame.fill", color: YanTheme.apricotWarm)
                statTile(title: "最長連續紀錄", value: "\(streakSummary.longestStreakDays) 天", icon: "trophy.fill", color: YanTheme.champagneGold)
                statTile(title: "累計複習張數", value: "\(streakSummary.totalCardsStudied) 張", icon: "rectangle.stack.fill", color: YanTheme.mauveAccent)
                statTile(title: "平均答對率", value: "\(streakSummary.averageAccuracyPercent)%", icon: "checkmark.seal.fill", color: YanTheme.berrySuccess)
            }
            .padding(.vertical, 4)
        }
        .listRowBackground(YanTheme.cardSurface)
    }

    private func statTile(title: String, value: String, icon: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: icon)
                    .foregroundStyle(color)
                Spacer()
            }
            Text(value)
                .font(.title3.bold())
                .foregroundStyle(YanTheme.ink)
            Text(title)
                .font(.caption)
                .foregroundStyle(YanTheme.mutedInk)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(YanTheme.softSurface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var weeklyChartSection: some View {
        Section("近 7 日複習數量") {
            Chart(streakSummary.last7Days) { point in
                BarMark(
                    x: .value("日期", point.dayLabel),
                    y: .value("張數", point.cardsStudied)
                )
                .foregroundStyle(YanTheme.brandRose.gradient)
                .cornerRadius(5)
            }
            .frame(height: 170)
            .padding(.vertical, 6)
        }
        .listRowBackground(YanTheme.cardSurface)
    }

    private var masterySection: some View {
        Section("卡片熟悉度分佈（共 \(flashcards.count) 張）") {
            if flashcards.isEmpty {
                Text("尚無卡片資料")
                    .font(.caption)
                    .foregroundStyle(YanTheme.mutedInk)
            } else {
                Chart(masteryStats, id: \.label) { item in
                    BarMark(
                        x: .value("數量", item.count),
                        y: .value("狀態", item.label)
                    )
                    .foregroundStyle(item.color)
                    .cornerRadius(4)
                }
                .frame(height: 120)
                .padding(.vertical, 4)
            }
        }
        .listRowBackground(YanTheme.cardSurface)
    }

    private var reminderSection: some View {
        Section {
            Toggle("開啟每日複習本機提醒", isOn: $reminderEnabled)
                .onChange(of: reminderEnabled) { _, enabled in
                    if enabled {
                        scheduleReminder()
                    } else {
                        NotificationService.cancelDailyReminder()
                        notificationStatusMessage = "已關閉每日提醒"
                    }
                }

            if reminderEnabled {
                DatePicker("提醒時間", selection: $reminderTime, displayedComponents: .hourAndMinute)
                    .onChange(of: reminderTime) { _, _ in
                        scheduleReminder()
                    }
            }

            if let notificationStatusMessage {
                Text(notificationStatusMessage)
                    .font(.caption)
                    .foregroundStyle(YanTheme.mutedInk)
            }
        } header: {
            Text("每日學習提醒（$0 本機排程）")
        }
        .listRowBackground(YanTheme.cardSurface)
    }

    private var backupAndSyncSection: some View {
        Section {
            Button {
                showBatchImport = true
            } label: {
                Label("批次貼上 CSV / TSV 建卡", systemImage: "doc.plaintext")
            }

            Button {
                showPackageImporter = true
            } label: {
                Label("匯入 .yandeck 完整牌組檔（含照片與錄音）", systemImage: "square.and.arrow.down")
            }

            if let lastBackup = SyncService.lastBackupDate {
                Text("上次匯出完整備份：\(lastBackup.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(YanTheme.mutedInk)
            }
        } header: {
            Text("備份與跨裝置傳送")
        } footer: {
            Text("目前以「免費 Apple ID 安全簽章模式」運作（無付費帳號限制）；跨裝置傳送請於學習集內頁匯出 .yandeck 檔，透過 AirDrop 或「檔案」App 傳送。")
        }
        .listRowBackground(YanTheme.cardSurface)
    }

    private var optionalAISection: some View {
        Section {
            DisclosureGroup("進階：設定外部 API 端點 (BYOK)", isExpanded: $showBYOKConfig) {
                VStack(alignment: .leading, spacing: 10) {
                    YanFormFieldLabel(title: "API Endpoint", isOptional: true, subtitle: "相容 OpenAI Chat Completions 格式或本機 Ollama")
                    TextField("https://...", text: $byokEndpoint)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textFieldStyle(.roundedBorder)

                    YanFormFieldLabel(title: "API Key", isOptional: true)
                    SecureField("sk-...", text: $byokKey)
                        .textFieldStyle(.roundedBorder)

                    YanFormFieldLabel(title: "模型名稱", isOptional: true)
                    TextField("gpt-4o-mini", text: $byokModel)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textFieldStyle(.roundedBorder)

                    Button("儲存外部 API 設定") {
                        UserDefaults.standard.set(byokEndpoint.trimmingCharacters(in: .whitespacesAndNewlines), forKey: OptionalEndpointCardGenerator.endpointKey)
                        UserDefaults.standard.set(byokKey.trimmingCharacters(in: .whitespacesAndNewlines), forKey: OptionalEndpointCardGenerator.apiKeyStorageKey)
                        UserDefaults.standard.set(byokModel.trimmingCharacters(in: .whitespacesAndNewlines), forKey: OptionalEndpointCardGenerator.modelStorageKey)
                        YanHaptics.success()
                        byokSavedBanner = true
                    }
                    .buttonStyle(YanPrimaryButtonStyle())

                    if byokSavedBanner {
                        Label("已儲存外部 API 設定", systemImage: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(YanTheme.berrySuccess)
                    }
                }
                .padding(.vertical, 6)
            }
        } header: {
            Text("選配外部 AI 設定 (BYOK)")
        } footer: {
            Text("預設完全離線免費使用 Apple 內建模型與 NaturalLanguage 切卡，無須填寫任何金鑰。")
        }
        .listRowBackground(YanTheme.cardSurface)
    }

    private var storageSection: some View {
        Section("本機媒體儲存空間") {
            let mb = Double(MediaStore.shared.totalStorageBytes()) / (1024 * 1024)
            HStack {
                Text("學習集 / 卡片數")
                Spacer()
                Text("\(studySets.count) 組 · \(flashcards.count) 張")
                    .foregroundStyle(YanTheme.mutedInk)
            }
            HStack {
                Text("照片與錄音占用")
                Spacer()
                Text(String(format: "%.2f MB", mb))
                    .foregroundStyle(YanTheme.mutedInk)
            }

            Button("清理未使用的孤兒圖片與音檔") {
                let referenced = Set(flashcards.flatMap(\.referencedMediaFiles))
                let removed = MediaStore.shared.cleanupOrphanedMedia(referencedFiles: referenced)
                cleanedBytesText = "已檢查並清除 \(removed) 個未使用的快取媒體檔。"
            }

            if let cleanedBytesText {
                Text(cleanedBytesText)
                    .font(.caption)
                    .foregroundStyle(YanTheme.berrySuccess)
            }
        }
        .listRowBackground(YanTheme.cardSurface)
    }

    private func scheduleReminder() {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: reminderTime)
        let hour = comps.hour ?? 20
        let minute = comps.minute ?? 30
        Task {
            let ok = await NotificationService.scheduleDailyReminder(hour: hour, minute: minute)
            await MainActor.run {
                if ok {
                    notificationStatusMessage = String(format: "已排程每日 %02d:%02d 本機提醒", hour, minute)
                } else {
                    reminderEnabled = false
                    notificationStatusMessage = "未取得通知權限，請至 iOS 設定開啟通知。"
                }
            }
        }
    }

    private func handleImportPackage(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                let imported = try DeckPackageCodec.importPackage(data, into: modelContext)
                importAlertMessage = "成功匯入「\(imported.title)」（共 \(imported.cards.count) 張卡片）。"
            } catch {
                importAlertMessage = "匯入失敗：\(error.localizedDescription)"
            }
        case .failure(let error):
            importAlertMessage = "讀取檔案失敗：\(error.localizedDescription)"
        }
    }
}
