import SwiftUI
import SwiftData

struct FlashcardsStudyView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let studySet: StudySet
    let starredOnly: Bool
    let customCards: [Flashcard]?

    init(studySet: StudySet, starredOnly: Bool = false, customCards: [Flashcard]? = nil) {
        self.studySet = studySet
        self.starredOnly = starredOnly
        self.customCards = customCards
    }

    @State private var deck: [Flashcard] = []
    @State private var currentIndex = 0
    @State private var isFlipped = false
    @State private var dragOffset: CGSize = .zero
    @State private var isAnimatingTurn = false
    @State private var isFinished = false
    @State private var isShuffled = false
    @State private var autoSpeakOnFlip = false
    @State private var sessionStart = Date()

    @State private var speechService = SpeechService.shared
    @State private var audioService = AudioRecorderService.shared

    private var masteredInDeckCount: Int {
        deck.filter { $0.mastery == .mastered }.count
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if deck.isEmpty {
                    ContentUnavailableView(
                        starredOnly ? "沒有星號卡片" : "學習集尚無卡片",
                        systemImage: "rectangle.on.rectangle.slash",
                        description: Text(starredOnly ? "請先在卡片上點選 ⭐ 星號再進行重點複習。" : "請先新增至少一張單字卡。")
                    )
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
            .navigationTitle(studySet.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("結束") {
                        stopAudio()
                        dismiss()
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
            .onAppear {
                loadDeck()
            }
            .onDisappear {
                stopAudio()
            }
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
        let card = deck[currentIndex]
        let backImage = card.backImageFile ?? (card.occlusions.isEmpty ? nil : card.frontImageFile)
        let turnAngle = Double(max(min(dragOffset.width / 11.0, 24), -24))
        let pageFade = max(0.80, 1.0 - abs(Double(dragOffset.width)) / 920.0)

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

            ZStack {
                cardFace(
                    badge: "正面",
                    text: card.term,
                    morphology: card.phoneticOrMorphology,
                    imageFile: card.frontImageFile,
                    occlusions: card.occlusions,
                    revealOcclusions: false,
                    notes: nil,
                    languageCode: studySet.frontLang,
                    customAudioFile: card.customAudioFile,
                    isStarred: card.isStarred,
                    onToggleStar: { toggleStar(card) }
                )
                .opacity(isFlipped ? 0 : 1)

                cardFace(
                    badge: "背面",
                    text: card.definition,
                    morphology: card.phoneticOrMorphology,
                    imageFile: backImage,
                    occlusions: card.backImageFile == nil ? card.occlusions : [],
                    revealOcclusions: true,
                    notes: card.notes.isEmpty ? nil : card.notes,
                    languageCode: studySet.backLang,
                    customAudioFile: card.customAudioFile,
                    isStarred: card.isStarred,
                    onToggleStar: { toggleStar(card) }
                )
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                .opacity(isFlipped ? 1 : 0)
            }
            .rotation3DEffect(
                .degrees(isFlipped ? 180 : 0),
                axis: (x: 0, y: 1, z: 0),
                perspective: 0.65
            )
            .offset(x: dragOffset.width)
            .rotation3DEffect(
                .degrees(turnAngle),
                axis: (x: 0, y: 1, z: 0),
                anchor: dragOffset.width >= 0 ? .leading : .trailing,
                perspective: 0.55
            )
            .opacity(pageFade)
            .gesture(
                DragGesture(minimumDistance: 16)
                    .onChanged { value in
                        guard !isAnimatingTurn else { return }
                        if value.translation.width > 0 && currentIndex == 0 {
                            // Physical book cover resistance when swiping right at the first page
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
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                                dragOffset = .zero
                            }
                        }
                    }
            )
            .onTapGesture {
                flipActiveCard(card)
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
        let hasImage = imageFile != nil && MediaStore.shared.loadImage(fileName: imageFile) != nil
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
                        speechService.speak(text, languageCode: languageCode, slow: false)
                    } label: {
                        Image(systemName: speechService.isSpeaking ? "speaker.wave.3.fill" : "speaker.wave.2.fill")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(YanTheme.brandRose)
                            .symbolEffect(.pulse, isActive: speechService.isSpeaking)
                    }
                    .accessibilityLabel("正常語速朗讀")

                    YanHitIconButton {
                        YanHaptics.selection()
                        speechService.speak(text, languageCode: languageCode, slow: true)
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
                        audioService.play(fileName: customAudioFile)
                    } label: {
                        Image(systemName: audioService.isPlaying ? "stop.circle.fill" : "mic.circle.fill")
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

            if let imageFile, let uiImage = MediaStore.shared.loadImage(fileName: imageFile) {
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
                ViewThatFits(in: .vertical) {
                    wordContentBlock(text: text, morphology: morphology, notes: notes, hasImage: hasImage)
                    ScrollView {
                        wordContentBlock(text: text, morphology: morphology, notes: notes, hasImage: hasImage)
                    }
                    .frame(maxHeight: hasImage ? 150 : 260)
                }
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
        .shadow(color: YanTheme.brandRose.opacity(0.08), radius: 16, y: 6)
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
        let activeCard = deck[currentIndex]
        let isMastered = activeCard.mastery == .mastered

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
                activeCard.mastery = isMastered ? .learning : .mastered
                try? modelContext.save()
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
        VStack(spacing: 20) {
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

            Button("從頭再翻一輪") {
                restartRound(onlyUnlearned: false)
            }
            .buttonStyle(YanPrimaryButtonStyle())

            if !deck.isEmpty {
                Button("返回最後一張繼續看") {
                    isFinished = false
                    currentIndex = max(0, deck.count - 1)
                    isFlipped = false
                }
                .buttonStyle(YanSecondaryButtonStyle(fillsWidth: true))
            }

            let unmastered = deck.filter { $0.mastery != .mastered }
            if !unmastered.isEmpty && unmastered.count < deck.count {
                Button("只複習尚未熟記卡片（\(unmastered.count) 張）") {
                    restartRound(onlyUnlearned: true)
                }
                .buttonStyle(YanSecondaryButtonStyle(fillsWidth: true))
            }
        }
        .padding()
    }

    private func stopAudio() {
        speechService.stop()
        audioService.stopAll()
    }

    private func flipActiveCard(_ card: Flashcard) {
        YanHaptics.flip()
        withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) {
            isFlipped.toggle()
        }
        if autoSpeakOnFlip {
            let text = isFlipped ? card.definition : card.term
            let lang = isFlipped ? studySet.backLang : studySet.frontLang
            if !text.isEmpty {
                speechService.speak(text, languageCode: lang)
            }
        }
    }

    private func turnPage(forward: Bool) {
        guard !isAnimatingTurn else { return }
        if !forward && currentIndex == 0 {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                dragOffset = .zero
            }
            return
        }

        stopAudio()
        isAnimatingTurn = true
        YanHaptics.pageTurn()

        // Left swipe -> forward (exit left -430, enter from right +180)
        // Right swipe -> backward (exit right +430, enter from left -180)
        let exitX: CGFloat = forward ? -430 : 430
        withAnimation(.easeIn(duration: 0.17)) {
            dragOffset = CGSize(width: exitX, height: 0)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.17) {
            isFlipped = false
            if forward {
                if currentIndex + 1 < deck.count {
                    currentIndex += 1
                    dragOffset = CGSize(width: 180, height: 0)
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.85)) {
                        dragOffset = .zero
                    }
                } else {
                    dragOffset = .zero
                    recordSession()
                    YanHaptics.success()
                    isFinished = true
                }
            } else {
                currentIndex = max(0, currentIndex - 1)
                dragOffset = CGSize(width: -180, height: 0)
                withAnimation(.spring(response: 0.34, dampingFraction: 0.85)) {
                    dragOffset = .zero
                }
            }
            isAnimatingTurn = false
        }
    }

    private func loadDeck() {
        let base = customCards ?? (starredOnly ? studySet.starredCards : studySet.sortedCards)
        deck = isShuffled ? base.shuffled() : base
        currentIndex = 0
        isFlipped = false
        dragOffset = .zero
        isAnimatingTurn = false
        isFinished = false
        sessionStart = Date()
    }

    private func restartRound(onlyUnlearned: Bool) {
        let base = customCards ?? (starredOnly ? studySet.starredCards : studySet.sortedCards)
        let filtered = onlyUnlearned ? base.filter { $0.mastery != .mastered } : base
        deck = isShuffled ? filtered.shuffled() : filtered
        currentIndex = 0
        isFlipped = false
        dragOffset = .zero
        isAnimatingTurn = false
        isFinished = false
        sessionStart = Date()
    }

    private func toggleShuffle() {
        YanHaptics.selection()
        isShuffled.toggle()
        loadDeck()
    }

    private func toggleStar(_ card: Flashcard) {
        card.isStarred.toggle()
        try? modelContext.save()
    }

    private func recordSession() {
        let duration = max(1, Int(Date().timeIntervalSince(sessionStart)))
        let session = StudySession(
            setTitle: studySet.title,
            mode: .flashcards,
            totalCards: deck.count,
            correctCards: masteredInDeckCount,
            durationSeconds: duration
        )
        modelContext.insert(session)
        try? modelContext.save()
        WidgetSnapshotStore.refreshSnapshot(context: modelContext)
    }
}
