import SwiftUI
import SwiftData

struct FlashcardsStudyView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let setTitle: String
    let frontLang: String
    let backLang: String
    let initialItems: [CardDisplayItem]
    let starredOnly: Bool

    @State private var deck: [CardDisplayItem] = []
    @State private var currentIndex = 0
    @State private var isFlipped = false
    @State private var dragOffset: CGSize = .zero
    @State private var isAnimatingTurn = false
    @State private var isFinished = false
    @State private var isShuffled = false
    @State private var autoSpeakOnFlip = false
    @State private var sessionStart = Date()
    @State private var pendingEdits: [UUID: PendingCardEdit] = [:]
    @State private var didCommitAndExit = false

    struct PendingCardEdit {
        var isStarred: Bool?
        var mastery: MasteryLevel?
    }

    init(
        setTitle: String,
        frontLang: String,
        backLang: String,
        items: [CardDisplayItem],
        starredOnly: Bool = false
    ) {
        self.setTitle = setTitle
        self.frontLang = frontLang
        self.backLang = backLang
        self.initialItems = items
        self.starredOnly = starredOnly
        _deck = State(initialValue: items)
    }

    init(
        studySet: StudySet,
        starredOnly: Bool = false,
        customCards: [Flashcard]? = nil,
        prebuiltItems: [CardDisplayItem]? = nil
    ) {
        self.setTitle = studySet.title
        self.frontLang = studySet.frontLang
        self.backLang = studySet.backLang
        self.starredOnly = starredOnly
        let resolved: [CardDisplayItem]
        if let prebuiltItems {
            resolved = prebuiltItems
        } else {
            let source = customCards ?? (starredOnly ? studySet.starredCards : studySet.sortedCards)
            resolved = CardDisplayItem.makeList(
                from: source,
                defaultSetTitle: studySet.title,
                frontLang: studySet.frontLang,
                backLang: studySet.backLang
            )
        }
        self.initialItems = resolved
        _deck = State(initialValue: resolved)
    }

    private var masteredInDeckCount: Int {
        deck.reduce(0) { $0 + ($1.mastery == .mastered ? 1 : 0) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if deck.isEmpty {
                    emptyStateView
                } else if isFinished {
                    summaryView
                } else {
                    progressHeader
                    cardDeckArea
                    bottomPageBar
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(YanTheme.canvasGradient.ignoresSafeArea())
            .navigationTitle(setTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("結束") {
                        closeAndCommit()
                    }
                    .foregroundStyle(YanTheme.brandRose)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 4) {
                        YanHitIconButton {
                            toggleShuffle()
                        } label: {
                            Image(systemName: isShuffled ? "shuffle.circle.fill" : "shuffle")
                                .foregroundStyle(isShuffled ? YanTheme.brandRose : YanTheme.ink)
                        }
                        .accessibilityLabel("隨機洗牌")

                        Menu {
                            Toggle("翻面時自動朗讀", isOn: $autoSpeakOnFlip)
                            Button("從第一張重新開始") {
                                restartRound(onlyUnlearned: false)
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                                .foregroundStyle(YanTheme.ink)
                                .frame(minWidth: 44, minHeight: 44)
                        }
                    }
                }
            }
            .onDisappear {
                if !didCommitAndExit {
                    stopAudio()
                    scheduleDeferredCommitIfNeeded(recordSession: isFinished)
                }
            }
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 16) {
            ContentUnavailableView(
                starredOnly ? "沒有星號卡片" : "學習集尚無卡片",
                systemImage: "rectangle.on.rectangle.slash",
                description: Text(starredOnly ? "請先在卡片上點選 ⭐ 星號再進行重點複習。" : "請先新增至少一張單字卡。")
            )
            Button("返回") {
                closeAndCommit()
            }
            .buttonStyle(YanPrimaryButtonStyle())
        }
    }

    private var progressHeader: some View {
        VStack(spacing: 8) {
            HStack {
                Text("第 \(currentIndex + 1) / \(deck.count) 頁")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(YanTheme.ink)

                Spacer()

                Text("已熟記 \(masteredInDeckCount) / \(deck.count)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(YanTheme.mutedInk)
            }

            ProgressView(value: Double(currentIndex + 1), total: Double(max(deck.count, 1)))
                .tint(YanTheme.brandRose)
        }
    }

    private var cardDeckArea: some View {
        let item = deck[currentIndex]
        let backImage = item.backImageFile ?? (item.occlusions.isEmpty ? nil : item.frontImageFile)
        let swipeAngle = Double(max(min(dragOffset.width / 28.0, 10), -10))
        let pageFade = max(0.82, 1.0 - abs(Double(dragOffset.width)) / 920.0)

        return ZStack {
            if currentIndex + 1 < deck.count {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(YanTheme.cardSurface.opacity(0.68))
                    .overlay(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .stroke(YanTheme.border, lineWidth: 1)
                    )
                    .scaleEffect(0.96)
                    .offset(y: 10)
            }

            // Single-face lazy rendering avoids mounting & measuring both front/back trees during transitions
            Group {
                if isFlipped {
                    cardFace(
                        badge: "背面",
                        text: item.definition,
                        morphology: item.phoneticOrMorphology,
                        imageFile: backImage,
                        occlusions: item.backImageFile == nil ? item.occlusions : [],
                        revealOcclusions: true,
                        notes: item.notes.isEmpty ? nil : item.notes,
                        languageCode: backLang,
                        customAudioFile: item.customAudioFile,
                        isStarred: item.isStarred,
                        onToggleStar: { toggleStar(at: currentIndex) }
                    )
                    .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                } else {
                    cardFace(
                        badge: "正面",
                        text: item.term,
                        morphology: item.phoneticOrMorphology,
                        imageFile: item.frontImageFile,
                        occlusions: item.occlusions,
                        revealOcclusions: false,
                        notes: nil,
                        languageCode: frontLang,
                        customAudioFile: item.customAudioFile,
                        isStarred: item.isStarred,
                        onToggleStar: { toggleStar(at: currentIndex) }
                    )
                }
            }
            .id(item.id)
            .rotation3DEffect(
                .degrees(isFlipped ? 180 : 0),
                axis: (x: 0, y: 1, z: 0),
                perspective: 0.5
            )
            .offset(x: dragOffset.width)
            .rotationEffect(.degrees(swipeAngle))
            .opacity(pageFade)
            .gesture(
                DragGesture(minimumDistance: 16)
                    .onChanged { value in
                        guard !isAnimatingTurn else { return }
                        if value.translation.width > 0 && currentIndex == 0 {
                            dragOffset = CGSize(width: value.translation.width * 0.22, height: 0)
                        } else {
                            dragOffset = CGSize(width: value.translation.width, height: 0)
                        }
                    }
                    .onEnded { value in
                        guard !isAnimatingTurn else { return }
                        let dx = value.translation.width
                        let predicted = value.predictedEndTranslation.width

                        // Left swipe -> Next card; Right swipe -> Previous card
                        if dx < -55 || predicted < -105 {
                            turnPage(forward: true)
                        } else if (dx > 55 || predicted > 105) && currentIndex > 0 {
                            turnPage(forward: false)
                        } else {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.84)) {
                                dragOffset = .zero
                            }
                        }
                    }
            )
            .onTapGesture {
                flipActiveCard(item)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func cardFace(
        badge: String,
        text: String,
        morphology: String,
        imageFile: String?,
        occlusions: [OcclusionRect],
        revealOcclusions: Bool,
        notes: String?,
        languageCode: String,
        customAudioFile: String?,
        isStarred: Bool,
        onToggleStar: @escaping () -> Void
    ) -> some View {
        let uiImage = imageFile.flatMap { MediaStore.shared.loadImage(fileName: $0) }
        let hasImage = uiImage != nil
        let hasText = !text.isEmpty

        return VStack(spacing: 12) {
            HStack(spacing: 4) {
                Text(badge)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(YanTheme.softSurface)
                    .foregroundStyle(YanTheme.brandRose)
                    .clipShape(Capsule())

                if hasText {
                    YanHitIconButton {
                        YanHaptics.selection()
                        SpeechService.shared.speak(text, languageCode: languageCode, slow: false)
                    } label: {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(YanTheme.brandRose)
                    }
                    .accessibilityLabel("正常語速朗讀")

                    YanHitIconButton {
                        YanHaptics.selection()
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
                        YanHaptics.selection()
                        AudioRecorderService.shared.play(fileName: customAudioFile)
                    } label: {
                        Image(systemName: "mic.circle.fill")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(YanTheme.mauveAccent)
                    }
                    .accessibilityLabel("播放自訂錄音")
                }

                Spacer()

                YanHitIconButton {
                    YanHaptics.selection()
                    onToggleStar()
                } label: {
                    Image(systemName: isStarred ? "star.fill" : "star")
                        .font(.title3)
                        .foregroundStyle(isStarred ? YanTheme.champagneGold : YanTheme.mutedInk)
                }
                .accessibilityLabel(isStarred ? "取消星號" : "加入星號")
            }

            Spacer(minLength: 4)

            if let uiImage {
                Group {
                    if !occlusions.isEmpty {
                        let aspect = max(uiImage.size.width, 1) / max(uiImage.size.height, 1)
                        OccludedImageView(image: uiImage, occlusions: occlusions, revealAll: revealOcclusions)
                            .aspectRatio(aspect, contentMode: .fit)
                            .frame(maxHeight: hasText ? 215 : 275)
                    } else {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: hasText ? 210 : 285)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(YanTheme.border, lineWidth: 1)
                )
            }

            if hasText {
                wordContentBlock(text: text, morphology: morphology, notes: notes, hasImage: hasImage)
            } else if let notes {
                Text(notes)
                    .font(.callout)
                    .foregroundStyle(YanTheme.mutedInk)
                    .multilineTextAlignment(.center)
            }

            Spacer(minLength: 4)

            Text(occlusions.isEmpty ? "點按翻面 · 左滑下一張 · 右滑上一張" : "點按遮罩偷看 · 左滑下一張 · 右滑上一張")
                .font(.caption2)
                .foregroundStyle(YanTheme.mutedInk.opacity(0.8))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(YanTheme.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(YanTheme.border, lineWidth: 1)
        )
        .shadow(color: YanTheme.brandRose.opacity(0.06), radius: 6, y: 3)
    }

    @ViewBuilder
    private func wordContentBlock(text: String, morphology: String, notes: String?, hasImage: Bool) -> some View {
        VStack(spacing: 8) {
            Text(text)
                .font(
                    text.count <= 32
                    ? .system(hasImage ? .title2 : .title, design: .rounded, weight: .bold)
                    : .title3.weight(.semibold)
                )
                .multilineTextAlignment(.center)
                .foregroundStyle(YanTheme.ink)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity)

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
                    .padding(.horizontal, 6)
            }
        }
        .padding(.vertical, 4)
    }

    private var bottomPageBar: some View {
        let activeItem = deck[currentIndex]
        let isMastered = activeItem.mastery == .mastered

        return HStack(spacing: 10) {
            Button {
                turnPage(forward: false)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                    Text("上一張")
                }
            }
            .buttonStyle(YanPagePillButtonStyle())
            .disabled(currentIndex == 0 || isAnimatingTurn)

            Spacer(minLength: 4)

            Button {
                YanHaptics.selection()
                toggleMastered(at: currentIndex)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: isMastered ? "checkmark.circle.fill" : "circle")
                    Text(isMastered ? "已熟記" : "標記熟記")
                }
            }
            .buttonStyle(YanPagePillButtonStyle(isHighlighted: isMastered, highlightColor: YanTheme.berrySuccess))

            Spacer(minLength: 4)

            Button {
                turnPage(forward: true)
            } label: {
                HStack(spacing: 4) {
                    Text(currentIndex + 1 < deck.count ? "下一張" : "完成")
                    Image(systemName: "chevron.right")
                }
            }
            .buttonStyle(YanPagePillButtonStyle(isHighlighted: true, highlightColor: YanTheme.brandRose))
            .disabled(isAnimatingTurn)
        }
        .padding(.top, 4)
    }

    private var summaryView: some View {
        VStack(spacing: 18) {
            Image(systemName: "book.pages.fill")
                .font(.system(size: 54))
                .foregroundStyle(YanTheme.brandRose)

            Text("本輪翻卡完成！")
                .font(.title.bold())
                .foregroundStyle(YanTheme.ink)

            HStack(spacing: 24) {
                VStack(spacing: 4) {
                    Text("\(deck.count)")
                        .font(.title2.bold())
                        .foregroundStyle(YanTheme.ink)
                    Text("已瀏覽")
                        .font(.caption)
                        .foregroundStyle(YanTheme.mutedInk)
                }
                VStack(spacing: 4) {
                    Text("\(masteredInDeckCount)")
                        .font(.title2.bold())
                        .foregroundStyle(YanTheme.berrySuccess)
                    Text("已標記熟記")
                        .font(.caption)
                        .foregroundStyle(YanTheme.mutedInk)
                }
            }
            .padding()
            .frame(maxWidth: .infinity)
            .background(YanTheme.cardSurface)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(YanTheme.border, lineWidth: 1))

            Button("完成並返回") {
                closeAndCommit()
            }
            .buttonStyle(YanPrimaryButtonStyle())

            Button("從頭再翻一輪") {
                restartRound(onlyUnlearned: false)
            }
            .buttonStyle(YanSecondaryButtonStyle(fillsWidth: true))

            if !deck.isEmpty {
                Button("返回最後一張繼續看") {
                    isFinished = false
                    currentIndex = max(0, deck.count - 1)
                    isFlipped = false
                }
                .buttonStyle(YanSecondaryButtonStyle(fillsWidth: true))
            }

            let unmasteredCount = deck.reduce(0) { $0 + ($1.mastery != .mastered ? 1 : 0) }
            if unmasteredCount > 0 && unmasteredCount < deck.count {
                Button("只複習尚未熟記卡片（\(unmasteredCount) 張）") {
                    restartRound(onlyUnlearned: true)
                }
                .buttonStyle(YanSecondaryButtonStyle(fillsWidth: true))
            }
        }
        .padding()
    }

    private func stopAudio() {
        SpeechService.shared.stop()
        AudioRecorderService.shared.stopAll()
    }

    private func flipActiveCard(_ item: CardDisplayItem) {
        YanHaptics.flip()
        withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
            isFlipped.toggle()
        }
        if autoSpeakOnFlip {
            let text = isFlipped ? item.definition : item.term
            let lang = isFlipped ? backLang : frontLang
            if !text.isEmpty {
                SpeechService.shared.speak(text, languageCode: lang)
            }
        }
    }

    private func turnPage(forward: Bool) {
        guard !isAnimatingTurn else { return }
        if !forward && currentIndex == 0 {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                dragOffset = .zero
            }
            return
        }

        stopAudio()
        isAnimatingTurn = true
        YanHaptics.pageTurn()

        let exitX: CGFloat = forward ? -430 : 430
        withAnimation(.easeIn(duration: 0.16)) {
            dragOffset = CGSize(width: exitX, height: 0)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
            isFlipped = false
            if forward {
                if currentIndex + 1 < deck.count {
                    currentIndex += 1
                    dragOffset = CGSize(width: 180, height: 0)
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                        dragOffset = .zero
                    }
                } else {
                    dragOffset = .zero
                    YanHaptics.success()
                    isFinished = true
                }
            } else {
                currentIndex = max(0, currentIndex - 1)
                dragOffset = CGSize(width: -180, height: 0)
                withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                    dragOffset = .zero
                }
            }
            isAnimatingTurn = false
        }
    }

    private func toggleShuffle() {
        YanHaptics.selection()
        isShuffled.toggle()
        deck = isShuffled ? deck.shuffled() : deck.sorted { $0.sortOrder < $1.sortOrder }
        currentIndex = 0
        isFlipped = false
        dragOffset = .zero
        isAnimatingTurn = false
        isFinished = false
    }

    private func restartRound(onlyUnlearned: Bool) {
        let base = onlyUnlearned ? deck.filter { $0.mastery != .mastered } : initialItems
        let synced = base.map { item -> CardDisplayItem in
            guard let edit = pendingEdits[item.id] else { return item }
            var copy = item
            if let s = edit.isStarred { copy.isStarred = s }
            if let m = edit.mastery { copy.mastery = m }
            return copy
        }
        deck = isShuffled ? synced.shuffled() : synced
        currentIndex = 0
        isFlipped = false
        dragOffset = .zero
        isAnimatingTurn = false
        isFinished = false
        sessionStart = Date()
    }

    private func toggleStar(at index: Int) {
        guard deck.indices.contains(index) else { return }
        let newValue = !deck[index].isStarred
        deck[index].isStarred = newValue
        let id = deck[index].id
        var edit = pendingEdits[id] ?? PendingCardEdit()
        edit.isStarred = newValue
        pendingEdits[id] = edit
    }

    private func toggleMastered(at index: Int) {
        guard deck.indices.contains(index) else { return }
        let newLevel: MasteryLevel = deck[index].mastery == .mastered ? .learning : .mastered
        deck[index].mastery = newLevel
        let id = deck[index].id
        var edit = pendingEdits[id] ?? PendingCardEdit()
        edit.mastery = newLevel
        pendingEdits[id] = edit
    }

    private func closeAndCommit() {
        guard !didCommitAndExit else { return }
        didCommitAndExit = true
        stopAudio()
        let record = isFinished
        dismiss()
        scheduleDeferredCommitIfNeeded(recordSession: record)
    }

    private func scheduleDeferredCommitIfNeeded(recordSession: Bool) {
        let edits = pendingEdits
        pendingEdits.removeAll()
        guard !edits.isEmpty || recordSession else { return }

        let ctx = modelContext
        let title = setTitle
        let total = deck.count
        let mastered = masteredInDeckCount
        let duration = max(1, Int(Date().timeIntervalSince(sessionStart)))

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(320))
            Self.persistChanges(
                edits: edits,
                recordSession: recordSession,
                setTitle: title,
                totalCards: total,
                masteredCards: mastered,
                durationSeconds: duration,
                context: ctx
            )
        }
    }

    @MainActor
    private static func persistChanges(
        edits: [UUID: PendingCardEdit],
        recordSession: Bool,
        setTitle: String,
        totalCards: Int,
        masteredCards: Int,
        durationSeconds: Int,
        context: ModelContext
    ) {
        if !edits.isEmpty {
            let cards = (try? context.fetch(FetchDescriptor<Flashcard>())) ?? []
            for card in cards {
                guard let edit = edits[card.id] else { continue }
                if let starred = edit.isStarred {
                    card.isStarred = starred
                }
                if let mastery = edit.mastery {
                    card.mastery = mastery
                }
            }
        }
        if recordSession {
            context.insert(
                StudySession(
                    setTitle: setTitle,
                    mode: .flashcards,
                    totalCards: totalCards,
                    correctCards: masteredCards,
                    durationSeconds: durationSeconds
                )
            )
        }
        try? context.save()
        WidgetSnapshotStore.refreshSnapshot(context: context)
    }
}
