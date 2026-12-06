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
                    .buttonStyle(YanSecondaryButtonStyle())
                } else if currentIndex >= queue.count {
                    finishedView
                } else {
                    headerView
                    cardArea
                    if isFlipped {
                        srsButtonsBar(for: queue[currentIndex])
                    } else {
                        Button("顯示答案") {
                            YanHaptics.flip()
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                                isFlipped = true
                            }
                        }
                        .buttonStyle(YanPrimaryButtonStyle())
                    }
                }
            }
            .padding()
            .background(YanTheme.canvasGradient.ignoresSafeArea())
            .navigationTitle(targetStudySet?.title ?? "今日間隔複習")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if showDismissButton {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("關閉") { dismiss() }
                            .foregroundStyle(YanTheme.brandRose)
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
                    .foregroundStyle(YanTheme.ink)
                Spacer()
                if let title = queue[currentIndex].studySet?.title {
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(YanTheme.mutedInk)
                }
            }
            ProgressView(value: Double(currentIndex), total: Double(max(queue.count, 1)))
                .tint(YanTheme.brandRose)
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
            YanHaptics.flip()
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
            HStack(spacing: 6) {
                Text(badge)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(YanTheme.softSurface)
                    .foregroundStyle(YanTheme.brandRose)
                    .clipShape(Capsule())

                if !text.isEmpty {
                    YanHitIconButton {
                        SpeechService.shared.speak(text, languageCode: languageCode)
                    } label: {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(YanTheme.brandRose)
                    }
                }

                if let customAudioFile {
                    YanHitIconButton {
                        AudioRecorderService.shared.play(fileName: customAudioFile)
                    } label: {
                        Image(systemName: "mic.circle.fill")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(YanTheme.mauveAccent)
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
                    .foregroundStyle(YanTheme.ink)
                    .multilineTextAlignment(.center)
            }

            if let notes {
                Text(notes)
                    .font(.callout)
                    .foregroundStyle(YanTheme.mutedInk)
                    .multilineTextAlignment(.center)
            }

            Spacer(minLength: 4)
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(YanTheme.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(YanTheme.border, lineWidth: 1))
        .shadow(color: YanTheme.brandRose.opacity(0.08), radius: 14, y: 5)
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
                            .lineLimit(1)
                        Text(SRSEngine.intervalLabel(for: rating, state: state))
                            .font(.caption2)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(color(for: rating).opacity(0.16))
                    .foregroundStyle(color(for: rating))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(color(for: rating).opacity(0.35), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func color(for rating: SRSRating) -> Color {
        switch rating {
        case .again: return YanTheme.coralAlert
        case .hard: return YanTheme.apricotWarm
        case .good: return YanTheme.brandRose
        case .easy: return YanTheme.mauveAccent
        }
    }

    private var finishedView: some View {
        VStack(spacing: 18) {
            Image(systemName: "brain.head.profile")
                .font(.system(size: 54))
                .foregroundStyle(YanTheme.brandRose)
            Text("今日間隔記憶已完成！")
                .font(.title.bold())
                .foregroundStyle(YanTheme.ink)
            Text("本次共複習 \(reviewedCount) 張卡片")
                .foregroundStyle(YanTheme.mutedInk)
            Button("重新載入待複習") {
                loadDueQueue()
            }
            .buttonStyle(YanPrimaryButtonStyle())
        }
        .padding()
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
        YanHaptics.selection()
        SRSEngine.apply(rating: rating, to: card)
        reviewedCount += 1
        if rating == .good || rating == .easy {
            goodOrEasyCount += 1
        }
        try? modelContext.save()

        if rating == .again {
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
