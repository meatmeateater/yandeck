import SwiftUI
import SwiftData

struct SRSReviewView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let targetStudySet: StudySet?
    let showDismissButton: Bool

    @Query(sort: \Flashcard.nextReviewAt) private var allCards: [Flashcard]

    @State private var queue: [Flashcard] = []
    @State private var currentIndex = 0
    @State private var isFlipped = false
    @State private var reviewedCount = 0
    @State private var goodOrEasyCount = 0
    @State private var sessionStart = Date()

    init(targetStudySet: StudySet? = nil, showDismissButton: Bool = false) {
        self.targetStudySet = targetStudySet
        self.showDismissButton = showDismissButton
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if queue.isEmpty {
                    ContentUnavailableView(
                        "今日到期卡片已全部複習完成！",
                        systemImage: "sparkles",
                        description: Text("目前沒有到期的間隔記憶卡片。你可以回到「學習集」繼續探索或重新整理。")
                    )
                    Button("重新檢查到期卡片") {
                        loadDueQueue()
                    }
                    .buttonStyle(.bordered)
                } else if currentIndex >= queue.count {
                    finishedView
                } else {
                    headerView
                    cardArea
                    if isFlipped {
                        srsButtonsBar(for: queue[currentIndex])
                    } else {
                        Button("顯示答案") {
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                                isFlipped = true
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding()
            .navigationTitle(targetStudySet?.title ?? "今日間隔複習")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if showDismissButton {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("關閉") { dismiss() }
                    }
                }
            }
            .onAppear {
                loadDueQueue()
            }
        }
    }

    private var headerView: some View {
        VStack(spacing: 6) {
            HStack {
                Text("剩餘 \(max(0, queue.count - currentIndex)) 張")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if let title = queue[currentIndex].studySet?.title {
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            ProgressView(value: Double(currentIndex), total: Double(max(queue.count, 1)))
        }
    }

    private var cardArea: some View {
        let card = queue[currentIndex]
        let backImage = card.backImageFile ?? (card.occlusions.isEmpty ? nil : card.frontImageFile)
        return ZStack {
            srsCardFace(
                badge: "正面",
                text: card.term,
                imageFile: card.frontImageFile,
                occlusions: card.occlusions,
                revealOcclusions: false,
                notes: nil,
                languageCode: card.studySet?.frontLang ?? "en-US",
                customAudioFile: card.customAudioFile
            )
            .opacity(isFlipped ? 0 : 1)

            srsCardFace(
                badge: "背面",
                text: card.definition,
                imageFile: backImage,
                occlusions: card.backImageFile == nil ? card.occlusions : [],
                revealOcclusions: true,
                notes: card.notes.isEmpty ? nil : card.notes,
                languageCode: card.studySet?.backLang ?? "zh-TW",
                customAudioFile: card.customAudioFile
            )
            .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
            .opacity(isFlipped ? 1 : 0)
        }
        .rotation3DEffect(.degrees(isFlipped ? 180 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.65)
        .onTapGesture {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                isFlipped.toggle()
            }
        }
        .onDisappear {
            SpeechService.shared.stop()
            AudioRecorderService.shared.stopAll()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func srsCardFace(
        badge: String,
        text: String,
        imageFile: String?,
        occlusions: [OcclusionRect],
        revealOcclusions: Bool,
        notes: String?,
        languageCode: String,
        customAudioFile: String?
    ) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                Text(badge)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.accentColor.opacity(0.14))
                    .foregroundStyle(Color.accentColor)
                    .clipShape(Capsule())

                if !text.isEmpty {
                    Button {
                        SpeechService.shared.speak(text, languageCode: languageCode)
                    } label: {
                        Image(systemName: "speaker.wave.2.circle.fill")
                            .font(.title3)
                            .foregroundStyle(Color.accentColor)
                    }
                }

                if let customAudioFile {
                    Button {
                        AudioRecorderService.shared.play(fileName: customAudioFile)
                    } label: {
                        Image(systemName: "mic.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.purple)
                    }
                }

                Spacer()
            }

            Spacer(minLength: 4)

            if let imageFile, let img = MediaStore.shared.loadImage(fileName: imageFile) {
                if !occlusions.isEmpty {
                    OccludedImageView(image: img, occlusions: occlusions, revealAll: revealOcclusions)
                        .frame(height: 190)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                } else {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 190)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }

            if !text.isEmpty {
                Text(text)
                    .font(.title2.weight(.semibold))
                    .multilineTextAlignment(.center)
            }

            if let notes {
                Text(notes)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Spacer(minLength: 4)
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .shadow(color: .black.opacity(0.08), radius: 12, y: 5)
    }

    private func srsButtonsBar(for card: Flashcard) -> some View {
        let state = SRSState(card: card)
        return HStack(spacing: 8) {
            ForEach(SRSRating.allCases) { rating in
                Button {
                    submitRating(rating, for: card)
                } label: {
                    VStack(spacing: 3) {
                        Text(rating.title)
                            .font(.subheadline.weight(.bold))
                        Text(SRSEngine.intervalLabel(for: rating, state: state))
                            .font(.caption2)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(color(for: rating).opacity(0.16))
                    .foregroundStyle(color(for: rating))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }

    private func color(for rating: SRSRating) -> Color {
        switch rating {
        case .again: return .red
        case .hard: return .orange
        case .good: return .green
        case .easy: return .blue
        }
    }

    private var finishedView: some View {
        VStack(spacing: 18) {
            Image(systemName: "brain.head.profile")
                .font(.system(size: 54))
                .foregroundStyle(Color.accentColor)
            Text("今日間隔記憶已完成！")
                .font(.title.bold())
            Text("本次共複習 \(reviewedCount) 張卡片")
                .foregroundStyle(.secondary)
            Button("重新載入待複習") {
                loadDueQueue()
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private func loadDueQueue() {
        let now = Date()
        if let targetStudySet {
            queue = targetStudySet.dueCards(asOf: now)
        } else {
            queue = allCards.filter { $0.nextReviewAt <= now }
        }
        currentIndex = 0
        isFlipped = false
        reviewedCount = 0
        goodOrEasyCount = 0
        sessionStart = Date()
    }

    private func submitRating(_ rating: SRSRating, for card: Flashcard) {
        SRSEngine.apply(rating: rating, to: card)
        reviewedCount += 1
        if rating == .good || rating == .easy {
            goodOrEasyCount += 1
        }
        try? modelContext.save()

        if rating == .again {
            // Re-queue once at the end of current session for immediate reinforcement
            queue.append(card)
        }

        isFlipped = false
        currentIndex += 1
        if currentIndex >= queue.count {
            let duration = max(1, Int(Date().timeIntervalSince(sessionStart)))
            modelContext.insert(
                StudySession(
                    setTitle: targetStudySet?.title ?? "每日間隔複習",
                    mode: .srs,
                    totalCards: reviewedCount,
                    correctCards: goodOrEasyCount,
                    durationSeconds: duration
                )
            )
            try? modelContext.save()
            WidgetSnapshotStore.refreshSnapshot(context: modelContext)
        }
    }
}
