import SwiftUI
import SwiftData

struct MatchGameView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Bindable var studySet: StudySet
    let cards: [Flashcard]

    @State private var tiles: [MatchTile] = []
    @State private var matchedPairIDs: Set<UUID> = []
    @State private var selectedTileID: UUID?
    @State private var mismatchedIDs: Set<UUID> = []
    @State private var startDate = Date()
    @State private var elapsedSeconds: Double = 0
    @State private var isFinished = false
    @State private var isNewRecord = false
    @State private var timer: Timer?

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if tiles.isEmpty {
                    ContentUnavailableView(
                        "卡片數量不足",
                        systemImage: "square.grid.2x2",
                        description: Text("配對消除遊戲至少需要 2 張有效單字卡。")
                    )
                } else if isFinished {
                    summaryView
                } else {
                    HStack {
                        Label(String(format: "%.1f 秒", elapsedSeconds), systemImage: "timer")
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(YanTheme.ink)
                        Spacer()
                        if let best = studySet.bestMatchTime {
                            Text(String(format: "最佳 %.1f 秒", best))
                                .font(.caption)
                                .foregroundStyle(YanTheme.apricotWarm)
                        }
                    }
                    .padding(.horizontal, 4)

                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 10) {
                            ForEach(tiles) { tile in
                                tileView(tile)
                            }
                        }
                    }
                }
            }
            .padding()
            .background(YanTheme.canvasGradient.ignoresSafeArea())
            .navigationTitle("配對消除")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("結束") {
                        stopTimer()
                        dismiss()
                    }
                    .foregroundStyle(YanTheme.brandRose)
                }
            }
            .onAppear { startGame() }
            .onDisappear { stopTimer() }
        }
    }

    private func tileView(_ tile: MatchTile) -> some View {
        let isMatched = matchedPairIDs.contains(tile.pairID)
        let isSelected = selectedTileID == tile.id
        let isMismatch = mismatchedIDs.contains(tile.id)

        return Button {
            handleTap(tile)
        } label: {
            VStack(spacing: 6) {
                if let imgFile = tile.imageFile,
                   let thumb = MediaStore.shared.loadThumbnail(fileName: imgFile) {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 54)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                if !tile.text.isEmpty {
                    Text(tile.text)
                        .font(.caption.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .foregroundStyle(YanTheme.ink)
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, minHeight: 105)
            .background(
                isMismatch ? YanTheme.coralAlert.opacity(0.22) :
                isSelected ? YanTheme.brandRose.opacity(0.20) :
                YanTheme.cardSurface
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(
                        isMismatch ? YanTheme.coralAlert :
                        isSelected ? YanTheme.brandRose : YanTheme.border,
                        lineWidth: isSelected || isMismatch ? 2 : 1
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(isMatched ? 0 : 1)
            .scaleEffect(isMatched ? 0.85 : 1)
            .animation(.easeOut(duration: 0.2), value: isMatched)
        }
        .buttonStyle(.plain)
        .disabled(isMatched || isMismatch)
    }

    private var summaryView: some View {
        VStack(spacing: 20) {
            Image(systemName: isNewRecord ? "crown.fill" : "flag.checkered")
                .font(.system(size: 54))
                .foregroundStyle(isNewRecord ? YanTheme.champagneGold : YanTheme.brandRose)
            Text(isNewRecord ? "刷新個人最佳紀錄！" : "全部配對完成！")
                .font(.title.bold())
                .foregroundStyle(YanTheme.ink)
            Text(String(format: "本次耗時 %.1f 秒", elapsedSeconds))
                .font(.title2.monospacedDigit())
                .foregroundStyle(YanTheme.brandRose)
            Button("完成並返回") {
                dismiss()
            }
            .buttonStyle(YanPrimaryButtonStyle())
            Button("再挑戰一次") {
                startGame()
            }
            .buttonStyle(YanSecondaryButtonStyle(fillsWidth: true))
        }
        .padding()
    }

    private func startGame() {
        stopTimer()
        let snapshots = cards.map(CardSnapshot.init)
        tiles = QuizEngine.generateMatchTiles(cards: snapshots, maxPairs: 6)
        matchedPairIDs = []
        selectedTileID = nil
        mismatchedIDs = []
        elapsedSeconds = 0
        isFinished = false
        isNewRecord = false

        guard !tiles.isEmpty else { return }
        startDate = Date()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
            elapsedSeconds = Date().timeIntervalSince(startDate)
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func handleTap(_ tile: MatchTile) {
        guard let firstID = selectedTileID else {
            YanHaptics.selection()
            selectedTileID = tile.id
            return
        }
        if firstID == tile.id {
            selectedTileID = nil
            return
        }
        guard let firstTile = tiles.first(where: { $0.id == firstID }) else {
            selectedTileID = tile.id
            return
        }

        if firstTile.pairID == tile.pairID && firstTile.side != tile.side {
            YanHaptics.success()
            matchedPairIDs.insert(tile.pairID)
            selectedTileID = nil

            let totalPairs = Set(tiles.map(\.pairID)).count
            if matchedPairIDs.count == totalPairs {
                finishGame(pairCount: totalPairs)
            }
        } else {
            YanHaptics.warning()
            mismatchedIDs = [firstID, tile.id]
            selectedTileID = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                mismatchedIDs = []
            }
        }
    }

    private func finishGame(pairCount: Int) {
        stopTimer()
        elapsedSeconds = Date().timeIntervalSince(startDate)
        let finalElapsed = elapsedSeconds
        let prevBest = studySet.bestMatchTime
        let newRecord = prevBest == nil || finalElapsed < (prevBest ?? .greatestFiniteMagnitude)
        isNewRecord = newRecord
        isFinished = true

        let targetSet = studySet
        let ctx = modelContext
        let title = studySet.title
        Task { @MainActor in
            await Task.yield()
            if newRecord {
                targetSet.bestMatchTime = finalElapsed
            }
            ctx.insert(
                StudySession(
                    setTitle: title,
                    mode: .match,
                    totalCards: pairCount,
                    correctCards: pairCount,
                    durationSeconds: max(1, Int(round(finalElapsed)))
                )
            )
            try? ctx.save()
            WidgetSnapshotStore.refreshSnapshot(context: ctx)
        }
    }
}
