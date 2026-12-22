import SwiftUI
import SwiftData

struct SRSReviewView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let targetStudySet: StudySet?
    let showDismissButton: Bool
    var onSwitchToCoach: (() -> Void)? = nil

    @State private var fetchedAllCards: [Flashcard] = []
    @State private var queue: [Flashcard] = []
    @State private var dailySummary: DailyQueueResult?
    @State private var currentIndex = 0
    @State private var isFlipped = false
    @State private var reviewedCount = 0
    @State private var goodOrEasyCount = 0
    @State private var workingStates: [UUID: FSRSState] = [:]
    @State private var pendingRatings: [(card: Flashcard, rating: SRSRating)] = []
    @State private var sessionRecorded = false
    @State private var smoothedMessage: String?
    @State private var sessionStart = Date()

    init(
        targetStudySet: StudySet? = nil,
        showDismissButton: Bool = false,
        onSwitchToCoach: (() -> Void)? = nil
    ) {
        self.targetStudySet = targetStudySet
        self.showDismissButton = showDismissButton
        self.onSwitchToCoach = onSwitchToCoach
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if queue.isEmpty {
                    ContentUnavailableView(
                        "今日 FSRS 複習已完成！",
                        systemImage: "sparkles",
                        description: Text("目前沒有到期的記憶卡片，新詞也已達今日上限。你可以返回學習集或額外加練。")
                    )
                    if showDismissButton {
                        Button("完成並返回") {
                            closeAndCommit()
                        }
                        .buttonStyle(YanPrimaryButtonStyle())
                    }
                    Button("額外加練 10 張") {
                        loadDueQueue(extraNewBonus: 10)
                    }
                    .buttonStyle(YanSecondaryButtonStyle(fillsWidth: true))
                } else if currentIndex >= queue.count {
                    finishedView
                } else {
                    if let dailySummary, dailySummary.needsBacklogSmoothing && currentIndex == 0 {
                        backlogShieldBanner(count: dailySummary.dueReviews.count)
                    }
                    if let smoothedMessage {
                        Text(smoothedMessage)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(YanTheme.berrySuccess)
                    }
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
            .navigationTitle(targetStudySet?.title ?? "FSRS 間隔記憶")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if showDismissButton {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("關閉") {
                            closeAndCommit()
                        }
                        .foregroundStyle(YanTheme.brandRose)
                    }
                }
                if let onSwitchToCoach {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            SpeechService.shared.stop()
                            AudioRecorderService.shared.stopAll()
                            scheduleDeferredCommit()
                            onSwitchToCoach()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "sparkles")
                                    .font(.caption.weight(.semibold))
                                Text("智慧題型")
                                    .font(.caption.weight(.semibold))
                            }
                            .foregroundStyle(YanTheme.brandRose)
                            .padding(.horizontal, 6)
                        }
                        .accessibilityLabel("切換回智慧練習模式")
                    }
                }
            }
            .onAppear {
                loadDueQueue()
            }
            .onDisappear {
                SpeechService.shared.stop()
                AudioRecorderService.shared.stopAll()
                scheduleDeferredCommit()
            }
        }
    }

    private func backlogShieldBanner(count: Int) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "shield.lefthalf.filled")
                .foregroundStyle(YanTheme.apricotWarm)
            VStack(alignment: .leading, spacing: 2) {
                Text("累積了 \(count) 張待複習卡片")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(YanTheme.ink)
                Text("防棄坑護盾可將超量卡片平滑攤提至未來 5 天")
                    .font(.caption2)
                    .foregroundStyle(YanTheme.mutedInk)
            }
            Spacer()
            Button("一鍵攤提") {
                let source = targetStudySet?.sortedCards ?? fetchedAllCards
                let moved = FSRSEngine.smoothOverdueBacklog(cards: source)
                try? modelContext.save()
                WidgetSnapshotStore.refreshSnapshot(context: modelContext)
                YanHaptics.success()
                smoothedMessage = "已平滑延後 \(moved) 張積欠卡片至未來 5 天。"
                loadDueQueue()
            }
            .buttonStyle(YanPagePillButtonStyle(isHighlighted: true, highlightColor: YanTheme.apricotWarm))
        }
        .padding(10)
        .background(YanTheme.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(YanTheme.apricotWarm.opacity(0.4), lineWidth: 1))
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
                morphology: card.phoneticOrMorphology,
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
                morphology: card.phoneticOrMorphology,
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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func srsCardFace(
        badge: String,
        text: String,
        morphology: String,
        imageFile: String?,
        occlusions: [OcclusionRect],
        revealOcclusions: Bool,
        notes: String?,
        languageCode: String,
        customAudioFile: String?
    ) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 4) {
                Text(badge)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(YanTheme.softSurface)
                    .foregroundStyle(YanTheme.brandRose)
                    .clipShape(Capsule())

                if !text.isEmpty {
                    YanHitIconButton {
                        SpeechService.shared.speak(text, languageCode: languageCode, slow: false)
                    } label: {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(YanTheme.brandRose)
                    }
                    .accessibilityLabel("正常語速朗讀")

                    YanHitIconButton {
                        SpeechService.shared.speak(text, languageCode: languageCode, slow: true)
                    } label: {
                        Image(systemName: "tortoise.fill")
                            .font(.subheadline)
                            .foregroundStyle(YanTheme.mauveAccent)
                    }
                    .accessibilityLabel("慢速拆音朗讀")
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
                    let aspect = max(img.size.width, 1) / max(img.size.height, 1)
                    OccludedImageView(image: img, occlusions: occlusions, revealAll: revealOcclusions)
                        .aspectRatio(aspect, contentMode: .fit)
                        .frame(maxHeight: 210)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(YanTheme.border, lineWidth: 1)
                        )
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

            if !morphology.isEmpty {
                Text(morphology)
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(YanTheme.softSurface)
                    .foregroundStyle(YanTheme.mauveAccent)
                    .clipShape(Capsule())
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
        let state = workingStates[card.id] ?? FSRSState(card: card)
        return HStack(spacing: 8) {
            ForEach(SRSRating.allCases) { rating in
                Button {
                    submitRating(rating, for: card)
                } label: {
                    VStack(spacing: 3) {
                        Text(rating.title)
                            .font(.subheadline.weight(.bold))
                            .lineLimit(1)
                        Text(FSRSEngine.intervalLabel(for: rating, state: state))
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
            Text("今日 FSRS 記憶已完成！")
                .font(.title.bold())
                .foregroundStyle(YanTheme.ink)
            Text("本次共複習 \(reviewedCount) 張卡片")
                .foregroundStyle(YanTheme.mutedInk)
            if showDismissButton {
                Button("完成並返回") {
                    closeAndCommit()
                }
                .buttonStyle(YanPrimaryButtonStyle())
            }
            Button("額外加練 10 張") {
                loadDueQueue(extraNewBonus: 10)
            }
            .buttonStyle(YanSecondaryButtonStyle(fillsWidth: true))
        }
        .padding()
    }

    private func loadDueQueue(extraNewBonus: Int = 0) {
        commitSessionIfNeeded()

        let source: [Flashcard]
        if let targetStudySet {
            source = targetStudySet.sortedCards
            fetchedAllCards = source
        } else {
            let fetched = (try? modelContext.fetch(FetchDescriptor<Flashcard>(sortBy: [SortDescriptor(\Flashcard.nextReviewAt)]))) ?? []
            fetchedAllCards = fetched
            source = fetched
        }

        var result = FSRSEngine.buildDailyQueue(from: source)
        var targetQueue = result.combinedQueue

        if extraNewBonus > 0 && targetQueue.isEmpty {
            let bonusNew = source
                .filter { FSRSState(card: $0).isNewCard }
                .sorted {
                    if $0.sortOrder != $1.sortOrder { return $0.sortOrder < $1.sortOrder }
                    return $0.createdAt < $1.createdAt
                }
                .prefix(extraNewBonus)
            let bonusList = bonusNew.isEmpty
                ? Array(source.sorted { $0.nextReviewAt < $1.nextReviewAt }.prefix(extraNewBonus))
                : Array(bonusNew)
            targetQueue = bonusList
            result = DailyQueueResult(
                dueReviews: [],
                newCardsForToday: bonusList,
                remainingNewPoolCount: max(0, source.count - bonusList.count),
                overdueCount: 0,
                dailyNewLimit: result.dailyNewLimit + extraNewBonus
            )
        }

        dailySummary = result
        queue = targetQueue
        workingStates = Dictionary(uniqueKeysWithValues: targetQueue.map { ($0.id, FSRSState(card: $0)) })
        pendingRatings = []
        sessionRecorded = false
        currentIndex = 0
        isFlipped = false
        reviewedCount = 0
        goodOrEasyCount = 0
        sessionStart = Date()
    }

    private func submitRating(_ rating: SRSRating, for card: Flashcard) {
        YanHaptics.selection()
        let currentState = workingStates[card.id] ?? FSRSState(card: card)
        let preview = FSRSEngine.review(state: currentState, rating: rating, now: Date())
        workingStates[card.id] = preview.state
        pendingRatings.append((card: card, rating: rating))

        reviewedCount += 1
        if rating == .good || rating == .easy {
            goodOrEasyCount += 1
        }

        if rating == .again {
            queue.append(card)
        }

        isFlipped = false
        currentIndex += 1
        if currentIndex >= queue.count {
            Task { @MainActor in
                await Task.yield()
                commitSessionIfNeeded()
            }
        }
    }

    private func closeAndCommit() {
        SpeechService.shared.stop()
        AudioRecorderService.shared.stopAll()
        dismiss()
        scheduleDeferredCommit()
    }

    private func scheduleDeferredCommit() {
        guard !pendingRatings.isEmpty || (!sessionRecorded && reviewedCount > 0) else {
            return
        }
        let ratingsSnapshot = pendingRatings
        pendingRatings.removeAll()
        let shouldRecord = !sessionRecorded && reviewedCount > 0
        if shouldRecord {
            sessionRecorded = true
        }
        let total = reviewedCount
        let correct = goodOrEasyCount
        let title = targetStudySet?.title ?? "每日間隔複習"
        let now = Date()
        let duration = max(1, Int(now.timeIntervalSince(sessionStart)))
        let ctx = modelContext

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(320))
            for entry in ratingsSnapshot {
                FSRSEngine.apply(rating: entry.rating, to: entry.card, now: now)
            }
            if shouldRecord {
                ctx.insert(
                    StudySession(
                        setTitle: title,
                        mode: .srs,
                        totalCards: total,
                        correctCards: correct,
                        durationSeconds: duration
                    )
                )
            }
            try? ctx.save()
            WidgetSnapshotStore.refreshSnapshot(context: ctx)
        }
    }

    private func commitSessionIfNeeded() {
        guard !pendingRatings.isEmpty || (!sessionRecorded && reviewedCount > 0) else {
            return
        }
        let now = Date()
        for entry in pendingRatings {
            FSRSEngine.apply(rating: entry.rating, to: entry.card, now: now)
        }
        pendingRatings.removeAll()

        if !sessionRecorded && reviewedCount > 0 {
            sessionRecorded = true
            let duration = max(1, Int(now.timeIntervalSince(sessionStart)))
            modelContext.insert(
                StudySession(
                    setTitle: targetStudySet?.title ?? "每日間隔複習",
                    mode: .srs,
                    totalCards: reviewedCount,
                    correctCards: goodOrEasyCount,
                    durationSeconds: duration
                )
            )
        }
        try? modelContext.save()
        WidgetSnapshotStore.refreshSnapshot(context: modelContext)
    }
}
