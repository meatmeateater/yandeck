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
                        Spacer()
                        if let best = studySet.bestMatchTime {
                            Text(String(format: "最佳 %.1f 秒", best))
                                .font(.caption)
                                .foregroundStyle(.secondary)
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
            .navigationTitle("配對消除")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("結束") {
                        stopTimer()
                        dismiss()
                    }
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
                        .foregroundStyle(.primary)
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, minHeight: 105)
            .background(
                isMismatch ? Color.red.opacity(0.2) :
                isSelected ? Color.accentColor.opacity(0.22) :
                Color(.secondarySystemGroupedBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(
                        isMismatch ? Color.red :
                        isSelected ? Color.accentColor : Color.secondary.opacity(0.2),
                        lineWidth: isSelected || isMismatch ? 2 : 1
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: 12))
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
                .foregroundStyle(isNewRecord ? .yellow : Color.accentColor)
            Text(isNewRecord ? "刷新個人最佳紀錄！" : "全部配對完成！")
                .font(.title.bold())
            Text(String(format: "本次耗時 %.1f 秒", elapsedSeconds))
                .font(.title2.monospacedDigit())
                .foregroundStyle(Color.accentColor)
            Button("再挑戰一次") {
                startGame()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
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
            matchedPairIDs.insert(tile.pairID)
            selectedTileID = nil

            let totalPairs = Set(tiles.map(\.pairID)).count
            if matchedPairIDs.count == totalPairs {
                finishGame(pairCount: totalPairs)
            }
        } else {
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
        if let prevBest = studySet.bestMatchTime {
            if elapsedSeconds < prevBest {
                studySet.bestMatchTime = elapsedSeconds
                isNewRecord = true
            }
        } else {
            studySet.bestMatchTime = elapsedSeconds
            isNewRecord = true
        }

        modelContext.insert(
            StudySession(
                setTitle: studySet.title,
                mode: .match,
                totalCards: pairCount,
                correctCards: pairCount,
                durationSeconds: max(1, Int(round(elapsedSeconds)))
            )
        )
        try? modelContext.save()
        isFinished = true
    }
}
