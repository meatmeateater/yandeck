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
    @State private var history: [(index: Int, previousMastery: MasteryLevel, knew: Bool)] = []
    @State private var knownCount = 0
    @State private var learningCount = 0
    @State private var isFinished = false
    @State private var isShuffled = false
    @State private var sessionStart = Date()

    @State private var speechService = SpeechService.shared
    @State private var audioService = AudioRecorderService.shared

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
                    controlBar
                }
            }
            .padding()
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
                    Button {
                        toggleShuffle()
                    } label: {
                        Image(systemName: isShuffled ? "shuffle.circle.fill" : "shuffle")
                    }
                    .accessibilityLabel("隨機洗牌")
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
                Text("第 \(currentIndex + 1) / \(deck.count) 張")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                HStack(spacing: 12) {
                    Label("\(learningCount)", systemImage: "arrow.counterclockwise")
                        .foregroundStyle(.orange)
                    Label("\(knownCount)", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
                .font(.subheadline.weight(.medium))
            }
            ProgressView(value: Double(currentIndex), total: Double(max(deck.count, 1)))
                .tint(Color.accentColor)
        }
    }

    private var cardDeckArea: some View {
        let card = deck[currentIndex]
        let swipeRatio = min(abs(dragOffset.width) / 140.0, 1.0)
        let isSwipingRight = dragOffset.width > 20
        let isSwipingLeft = dragOffset.width < -20

        let backImage = card.backImageFile ?? (card.occlusions.isEmpty ? nil : card.frontImageFile)

        return ZStack {
            ZStack {
                cardFace(
                    title: "正面",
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
                    title: "背面",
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
            .overlay(alignment: .topLeading) {
                if isSwipingRight {
                    swipeBadge(title: "已熟記", color: .green, systemImage: "checkmark")
                        .opacity(swipeRatio)
                        .padding(20)
                }
            }
            .overlay(alignment: .topTrailing) {
                if isSwipingLeft {
                    swipeBadge(title: "再複習", color: .orange, systemImage: "arrow.counterclockwise")
                        .opacity(swipeRatio)
                        .padding(20)
                }
            }
            .offset(x: dragOffset.width, y: dragOffset.height * 0.25)
            .rotationEffect(.degrees(Double(dragOffset.width / 24)))
            .gesture(
                DragGesture()
                    .onChanged { value in
                        dragOffset = value.translation
                    }
                    .onEnded { value in
                        if value.translation.width > 105 {
                            commitSwipe(knew: true)
                        } else if value.translation.width < -105 {
                            commitSwipe(knew: false)
                        } else {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                dragOffset = .zero
                            }
                        }
                    }
            )
            .onTapGesture {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) {
                    isFlipped.toggle()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func cardFace(
        title: String,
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
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.accentColor.opacity(0.12))
                    .foregroundStyle(Color.accentColor)
                    .clipShape(Capsule())

                if !text.isEmpty {
                    Button {
                        speechService.speak(text, languageCode: languageCode)
                    } label: {
                        Image(systemName: "speaker.wave.2.circle.fill")
                            .font(.title3)
                            .foregroundStyle(Color.accentColor)
                    }
                }

                if let customAudioFile {
                    Button {
                        audioService.play(fileName: customAudioFile)
                    } label: {
                        Image(systemName: audioService.isPlaying ? "stop.circle.fill" : "mic.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.purple)
                    }
                }

                Spacer()

                Button(action: onToggleStar) {
                    Image(systemName: isStarred ? "star.fill" : "star")
                        .font(.title3)
                        .foregroundStyle(isStarred ? .yellow : .secondary)
                }
            }

            Spacer(minLength: 4)

            if let imageFile, let uiImage = MediaStore.shared.loadImage(fileName: imageFile) {
                if !occlusions.isEmpty {
                    OccludedImageView(image: uiImage, occlusions: occlusions, revealAll: revealOcclusions)
                        .frame(height: text.isEmpty ? 260 : 190)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                } else {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: text.isEmpty ? 280 : 190)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            }

            if !text.isEmpty {
                ScrollView {
                    Text(text)
                        .font(.title2.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
                .frame(maxHeight: 150)
            }

            if let notes {
                Text(notes)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 8)
            }

            Spacer(minLength: 4)

            Text(occlusions.isEmpty ? "點擊卡片翻面 · 左右滑動分類" : "點擊遮罩可偷看 · 點擊卡片翻面")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .shadow(color: .black.opacity(0.08), radius: 14, y: 6)
    }

    private func swipeBadge(title: String, color: Color, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(.headline)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(color.opacity(0.9))
            .foregroundStyle(.white)
            .clipShape(Capsule())
    }

    private var controlBar: some View {
        HStack(spacing: 16) {
            Button {
                undoLast()
            } label: {
                Image(systemName: "arrow.uturn.backward.circle.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(history.isEmpty ? Color.secondary.opacity(0.35) : Color.secondary)
            }
            .disabled(history.isEmpty)

            Button {
                commitSwipe(knew: false)
            } label: {
                Label("再複習", systemImage: "xmark")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color.orange.opacity(0.16))
                    .foregroundStyle(.orange)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }

            Button {
                commitSwipe(knew: true)
            } label: {
                Label("已熟記", systemImage: "checkmark")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color.green.opacity(0.16))
                    .foregroundStyle(.green)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
        }
    }

    private var summaryView: some View {
        VStack(spacing: 20) {
            Image(systemName: "party.popper.fill")
                .font(.system(size: 56))
                .foregroundStyle(Color.accentColor)

            Text("本輪翻卡完成！")
                .font(.title.bold())

            HStack(spacing: 24) {
                VStack {
                    Text("\(knownCount)")
                        .font(.title2.bold())
                        .foregroundStyle(.green)
                    Text("已熟記")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                VStack {
                    Text("\(learningCount)")
                        .font(.title2.bold())
                        .foregroundStyle(.orange)
                    Text("需再複習")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding()
            .frame(maxWidth: .infinity)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16))

            Button("再練習一輪") {
                restartRound(onlyUnlearned: false)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            if learningCount > 0 {
                Button("只重練「需再複習」卡片") {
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

    private func loadDeck() {
        let base = starredOnly ? studySet.starredCards : studySet.sortedCards
        deck = isShuffled ? base.shuffled() : base
        currentIndex = 0
        isFlipped = false
        dragOffset = .zero
        history = []
        knownCount = 0
        learningCount = 0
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
        history = []
        knownCount = 0
        learningCount = 0
        isFinished = false
        sessionStart = Date()
    }

    private func toggleShuffle() {
        isShuffled.toggle()
        loadDeck()
    }

    private func toggleStar(_ card: Flashcard) {
        card.isStarred.toggle()
        try? modelContext.save()
    }

    private func commitSwipe(knew: Bool) {
        guard currentIndex < deck.count else { return }
        stopAudio()
        let card = deck[currentIndex]
        history.append((index: currentIndex, previousMastery: card.mastery, knew: knew))
        card.mastery = knew ? .mastered : .learning
        if knew {
            knownCount += 1
        } else {
            learningCount += 1
        }
        try? modelContext.save()

        let exitOffset: CGFloat = knew ? 420 : -420
        withAnimation(.easeIn(duration: 0.18)) {
            dragOffset = CGSize(width: exitOffset, height: 20)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            dragOffset = .zero
            isFlipped = false
            if currentIndex + 1 < deck.count {
                currentIndex += 1
            } else {
                recordSession()
                isFinished = true
            }
        }
    }

    private func undoLast() {
        guard let last = history.popLast(), last.index < deck.count else { return }
        let card = deck[last.index]
        card.mastery = last.previousMastery
        if last.knew {
            knownCount = max(0, knownCount - 1)
        } else {
            learningCount = max(0, learningCount - 1)
        }
        try? modelContext.save()
        currentIndex = last.index
        isFlipped = false
        dragOffset = .zero
    }

    private func recordSession() {
        let duration = max(1, Int(Date().timeIntervalSince(sessionStart)))
        let session = StudySession(
            setTitle: studySet.title,
            mode: .flashcards,
            totalCards: deck.count,
            correctCards: knownCount,
            durationSeconds: duration
        )
        modelContext.insert(session)
        try? modelContext.save()
        WidgetSnapshotStore.refreshSnapshot(context: modelContext)
    }
}
