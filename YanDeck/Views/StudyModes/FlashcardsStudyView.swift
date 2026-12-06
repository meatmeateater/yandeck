import SwiftUI
import SwiftData

struct FlashcardsStudyView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let studySet: StudySet
    let starredOnly: Bool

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
            .background(Color(.systemGroupedBackground))
            .navigationTitle(studySet.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("結束") {
                        stopAudio()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 4) {
                        YanHitIconButton {
                            toggleShuffle()
                        } label: {
                            Image(systemName: isShuffled ? "shuffle.circle.fill" : "shuffle")
                                .foregroundStyle(isShuffled ? Color.accentColor : .primary)
                        }
                        .accessibilityLabel("隨機洗牌")

                        Menu {
                            Toggle("翻面時自動朗讀", isOn: $autoSpeakOnFlip)
                            Button("從第一張重新開始") {
                                restartRound(onlyUnlearned: false)
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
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
                    .foregroundStyle(.primary)

                Spacer()

                Text("已熟記 \(masteredInDeckCount) / \(deck.count)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }

            ProgressView(value: Double(currentIndex + 1), total: Double(max(deck.count, 1)))
                .tint(Color.accentColor)
        }
    }

    private var cardDeckArea: some View {
        let card = deck[currentIndex]
        let backImage = card.backImageFile ?? (card.occlusions.isEmpty ? nil : card.frontImageFile)
        let turnAngle = Double(max(min(dragOffset.width / 11.0, 26), -26))
        let pageFade = max(0.78, 1.0 - abs(Double(dragOffset.width)) / 900.0)

        return ZStack {
            // Subtle physical page stack depth underneath
            if currentIndex + 1 < deck.count {
                RoundedRectangle(cornerRadius: 24)
                    .fill(Color(.secondarySystemGroupedBackground).opacity(0.65))
                    .overlay(
                        RoundedRectangle(cornerRadius: 24)
                            .stroke(Color.primary.opacity(0.05), lineWidth: 1)
                    )
                    .scaleEffect(0.96)
                    .offset(y: 10)
            }

            ZStack {
                cardFace(
                    badge: "正面",
                    text: card.term,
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
            // Book-turning glide & subtle hinge angle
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
                        if value.translation.width < 0 && currentIndex == 0 {
                            // Physical book cover resistance on first page
                            dragOffset = CGSize(width: value.translation.width * 0.22, height: 0)
                        } else {
                            dragOffset = CGSize(width: value.translation.width, height: 0)
                        }
                    }
                    .onEnded { value in
                        guard !isAnimatingTurn else { return }
                        let dx = value.translation.width
                        let predicted = value.predictedEndTranslation.width

                        if dx > 60 || predicted > 110 {
                            turnPage(forward: true)
                        } else if (dx < -60 || predicted < -110) && currentIndex > 0 {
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
            // Top minimal action bar with HIG 44x44pt hit targets
            HStack(spacing: 4) {
                Text(badge)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.accentColor.opacity(0.12))
                    .foregroundStyle(Color.accentColor)
                    .clipShape(Capsule())

                if hasText {
                    YanHitIconButton {
                        YanHaptics.selection()
                        speechService.speak(text, languageCode: languageCode)
                    } label: {
                        Image(systemName: speechService.isSpeaking ? "speaker.wave.3.fill" : "speaker.wave.2.fill")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                            .symbolEffect(.pulse, isActive: speechService.isSpeaking)
                    }
                    .accessibilityLabel("語音朗讀")
                }

                if let customAudioFile {
                    YanHitIconButton {
                        YanHaptics.selection()
                        audioService.play(fileName: customAudioFile)
                    } label: {
                        Image(systemName: audioService.isPlaying ? "stop.circle.fill" : "mic.circle.fill")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.purple)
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
                        .foregroundStyle(isStarred ? .yellow : .secondary)
                }
                .accessibilityLabel(isStarred ? "取消星號" : "加入星號")
            }

            Spacer(minLength: 4)

            // Unified Simultaneous Image + Word Stage
            if let imageFile, let uiImage = MediaStore.shared.loadImage(fileName: imageFile) {
                Group {
                    if !occlusions.isEmpty {
                        OccludedImageView(image: uiImage, occlusions: occlusions, revealAll: revealOcclusions)
                            .frame(height: hasText ? 205 : 270)
                    } else {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: hasText ? 210 : 285)
                    }
                }
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Color.primary.opacity(0.06), lineWidth: 1)
                )
            }

            if hasText {
                ViewThatFits(in: .vertical) {
                    wordContentBlock(text: text, notes: notes, hasImage: hasImage)
                    ScrollView {
                        wordContentBlock(text: text, notes: notes, hasImage: hasImage)
                    }
                    .frame(maxHeight: hasImage ? 150 : 260)
                }
            } else if let notes {
                Text(notes)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Spacer(minLength: 4)

            Text(occlusions.isEmpty ? "點按翻面 · 右滑下一張 · 左滑上一張" : "點按遮罩偷看 · 右滑下一張 · 左滑上一張")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .stroke(Color.primary.opacity(0.06), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.07), radius: 14, y: 6)
    }

    @ViewBuilder
    private func wordContentBlock(text: String, notes: String?, hasImage: Bool) -> some View {
        VStack(spacing: 8) {
            Text(text)
                .font(
                    text.count <= 32
                    ? .system(hasImage ? .title2 : .title, design: .rounded, weight: .bold)
                    : .title3.weight(.semibold)
                )
                .multilineTextAlignment(.center)
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity)

            if let notes {
                Text(notes)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 6)
            }
        }
        .padding(.vertical, 4)
    }

    private var bottomPageBar: some View {
        let activeCard = deck[currentIndex]
        let isMastered = activeCard.mastery == .mastered

        return HStack(spacing: 12) {
            Button {
                turnPage(forward: false)
            } label: {
                Label("上一張", systemImage: "chevron.left")
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
                    .padding(.horizontal, 12)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(Capsule())
            }
            .disabled(currentIndex == 0 || isAnimatingTurn)
            .opacity(currentIndex == 0 ? 0.35 : 1)

            Spacer()

            Button {
                YanHaptics.selection()
                activeCard.mastery = isMastered ? .learning : .mastered
                try? modelContext.save()
            } label: {
                Label(isMastered ? "已熟記" : "標記熟記", systemImage: isMastered ? "checkmark.circle.fill" : "circle")
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
                    .padding(.horizontal, 16)
                    .background(isMastered ? Color.green.opacity(0.16) : Color(.secondarySystemGroupedBackground))
                    .foregroundStyle(isMastered ? .green : .secondary)
                    .clipShape(Capsule())
            }

            Spacer()

            Button {
                turnPage(forward: true)
            } label: {
                HStack(spacing: 4) {
                    Text(currentIndex + 1 < deck.count ? "下一張" : "完成")
                    Image(systemName: "chevron.right")
                }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)
                .padding(.horizontal, 14)
                .background(Color.accentColor.opacity(0.14))
                .foregroundStyle(Color.accentColor)
                .clipShape(Capsule())
            }
            .disabled(isAnimatingTurn)
        }
        .padding(.top, 4)
    }

    private var summaryView: some View {
        VStack(spacing: 20) {
            Image(systemName: "book.pages.fill")
                .font(.system(size: 54))
                .foregroundStyle(Color.accentColor)

            Text("本輪翻卡完成！")
                .font(.title.bold())

            HStack(spacing: 24) {
                VStack(spacing: 4) {
                    Text("\(deck.count)")
                        .font(.title2.bold())
                    Text("已瀏覽")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                VStack(spacing: 4) {
                    Text("\(masteredInDeckCount)")
                        .font(.title2.bold())
                        .foregroundStyle(.green)
                    Text("已標記熟記")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding()
            .frame(maxWidth: .infinity)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16))

            Button("從頭再翻一輪") {
                restartRound(onlyUnlearned: false)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .frame(maxWidth: .infinity)

            if !deck.isEmpty {
                Button("返回最後一張繼續看") {
                    isFinished = false
                    currentIndex = max(0, deck.count - 1)
                    isFlipped = false
                }
                .buttonStyle(.bordered)
            }

            let unmastered = deck.filter { $0.mastery != .mastered }
            if !unmastered.isEmpty && unmastered.count < deck.count {
                Button("只複習尚未熟記卡片（\(unmastered.count) 張）") {
                    restartRound(onlyUnlearned: true)
                }
                .buttonStyle(.bordered)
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

        let exitX: CGFloat = forward ? 430 : -430
        withAnimation(.easeIn(duration: 0.17)) {
            dragOffset = CGSize(width: exitX, height: 0)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.17) {
            isFlipped = false
            if forward {
                if currentIndex + 1 < deck.count {
                    currentIndex += 1
                    dragOffset = CGSize(width: -180, height: 0)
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
                dragOffset = CGSize(width: 180, height: 0)
                withAnimation(.spring(response: 0.34, dampingFraction: 0.85)) {
                    dragOffset = .zero
                }
            }
            isAnimatingTurn = false
        }
    }

    private func loadDeck() {
        let base = starredOnly ? studySet.starredCards : studySet.sortedCards
        deck = isShuffled ? base.shuffled() : base
        currentIndex = 0
        isFlipped = false
        dragOffset = .zero
        isAnimatingTurn = false
        isFinished = false
        sessionStart = Date()
    }

    private func restartRound(onlyUnlearned: Bool) {
        let base = starredOnly ? studySet.starredCards : studySet.sortedCards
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
