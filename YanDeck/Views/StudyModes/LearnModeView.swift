import SwiftUI
import SwiftData

struct LearnModeView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let studySet: StudySet
    let cards: [Flashcard]

    @State private var direction: QuizDirection = .frontToBack
    @State private var questions: [MultipleChoiceQuestion] = []
    @State private var currentIndex = 0
    @State private var selectedOptionID: UUID?
    @State private var correctCount = 0
    @State private var wrongCardIDs: Set<UUID> = []
    @State private var pendingOutcomes: [(card: Flashcard, isCorrect: Bool)] = []
    @State private var isFinished = false
    @State private var sessionStart = Date()

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if questions.isEmpty {
                    ContentUnavailableView(
                        "卡片數量不足",
                        systemImage: "list.bullet.rectangle",
                        description: Text("選擇題模式至少需要 2 張有效單字卡。")
                    )
                } else if isFinished {
                    resultView
                } else {
                    progressHeader
                    questionCardView
                    optionsListView
                    if selectedOptionID != nil {
                        Button(currentIndex + 1 < questions.count ? "下一題" : "查看結果") {
                            advance()
                        }
                        .buttonStyle(YanPrimaryButtonStyle())
                    }
                }
            }
            .padding()
            .background(YanTheme.canvasGradient.ignoresSafeArea())
            .navigationTitle("選擇題模式")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("結束") { closeAndCommit() }
                        .foregroundStyle(YanTheme.brandRose)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Picker("方向", selection: $direction) {
                        ForEach(QuizDirection.allCases) { dir in
                            Text(dir == .frontToBack ? "正→背" : "背→正").tag(dir)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 120)
                }
            }
            .onAppear { startRound(with: cards) }
            .onDisappear { scheduleDeferredFlush(recordSession: false) }
            .onChange(of: direction) { _, _ in
                startRound(with: cards)
            }
        }
    }

    private var progressHeader: some View {
        VStack(spacing: 6) {
            HStack {
                Text("第 \(currentIndex + 1) / \(questions.count) 題")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(YanTheme.ink)
                Spacer()
                Text("答對 \(correctCount)")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(YanTheme.berrySuccess)
            }
            ProgressView(value: Double(currentIndex), total: Double(max(questions.count, 1)))
                .tint(YanTheme.brandRose)
        }
    }

    private var questionCardView: some View {
        let q = questions[currentIndex]
        return VStack(spacing: 12) {
            if let imgFile = q.promptImageFile,
               let img = MediaStore.shared.loadImage(fileName: imgFile) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 160)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            if !q.promptText.isEmpty {
                HStack(spacing: 8) {
                    Text(q.promptText)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(YanTheme.ink)
                        .multilineTextAlignment(.center)
                    YanHitIconButton {
                        let lang = direction == .frontToBack ? studySet.frontLang : studySet.backLang
                        SpeechService.shared.speak(q.promptText, languageCode: lang)
                    } label: {
                        Image(systemName: "speaker.wave.2.circle.fill")
                            .font(.title3)
                            .foregroundStyle(YanTheme.brandRose)
                    }
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(YanTheme.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(YanTheme.border, lineWidth: 1))
    }

    private var optionsListView: some View {
        let q = questions[currentIndex]
        return ViewThatFits(in: .vertical) {
            VStack(spacing: 10) {
                ForEach(q.options) { option in
                    optionButton(option, question: q)
                }
            }
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(q.options) { option in
                        optionButton(option, question: q)
                    }
                }
            }
        }
    }

    private func optionButton(_ option: MultipleChoiceOption, question: MultipleChoiceQuestion) -> some View {
        let isAnswered = selectedOptionID != nil
        let isSelected = selectedOptionID == option.id
        let isCorrect = option.id == question.correctOptionID

        let bgColor: Color = {
            guard isAnswered else { return YanTheme.cardSurface }
            if isCorrect { return YanTheme.berrySuccess.opacity(0.16) }
            if isSelected { return YanTheme.coralAlert.opacity(0.16) }
            return YanTheme.cardSurface
        }()

        let borderColor: Color = {
            guard isAnswered else { return YanTheme.border }
            if isCorrect { return YanTheme.berrySuccess }
            if isSelected { return YanTheme.coralAlert }
            return YanTheme.border
        }()

        return Button {
            guard selectedOptionID == nil else { return }
            withAnimation(.snappy(duration: 0.16)) {
                selectedOptionID = option.id
            }
            if let card = cards.first(where: { $0.id == question.cardID }) {
                pendingOutcomes.append((card: card, isCorrect: isCorrect))
            }
            if isCorrect {
                YanHaptics.success()
                correctCount += 1
            } else {
                YanHaptics.warning()
                wrongCardIDs.insert(question.cardID)
            }
        } label: {
            HStack(spacing: 12) {
                if let imgFile = option.imageFile,
                   let thumb = MediaStore.shared.loadThumbnail(fileName: imgFile) {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                Text(option.text.isEmpty ? "（圖片選項）" : option.text)
                    .font(.body.weight(.medium))
                    .foregroundStyle(YanTheme.ink)
                    .multilineTextAlignment(.leading)
                Spacer()
                if isAnswered && isCorrect {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(YanTheme.berrySuccess)
                } else if isAnswered && isSelected && !isCorrect {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(YanTheme.coralAlert)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity)
            .background(bgColor)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(borderColor, lineWidth: 1.5)
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(YanOptionChoiceButtonStyle())
    }

    private var resultView: some View {
        VStack(spacing: 20) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 54))
                .foregroundStyle(YanTheme.berrySuccess)
            Text("選擇題完成！")
                .font(.title.bold())
                .foregroundStyle(YanTheme.ink)
            Text("答對 \(correctCount) / \(questions.count) 題")
                .font(.title3)
                .foregroundStyle(YanTheme.mutedInk)

            Button("完成並返回") {
                closeAndCommit()
            }
            .buttonStyle(YanPrimaryButtonStyle())

            Button("重新測驗全部") {
                startRound(with: cards)
            }
            .buttonStyle(YanSecondaryButtonStyle(fillsWidth: true))

            if !wrongCardIDs.isEmpty {
                let missedCards = cards.filter { wrongCardIDs.contains($0.id) }
                if missedCards.count >= 2 {
                    Button("只複習錯題（\(missedCards.count) 張）") {
                        startRound(with: missedCards)
                    }
                    .buttonStyle(YanSecondaryButtonStyle(fillsWidth: true))
                }
            }
        }
        .padding()
    }

    private func startRound(with sourceCards: [Flashcard]) {
        let snapshots = sourceCards.map(CardSnapshot.init)
        questions = QuizEngine.generateMultipleChoice(cards: snapshots, direction: direction)
        currentIndex = 0
        selectedOptionID = nil
        correctCount = 0
        wrongCardIDs = []
        pendingOutcomes = []
        isFinished = false
        sessionStart = Date()
    }

    private func advance() {
        if currentIndex + 1 < questions.count {
            currentIndex += 1
            selectedOptionID = nil
        } else {
            isFinished = true
            Task { @MainActor in
                await Task.yield()
                flushPendingOutcomes(recordSession: true)
            }
        }
    }

    private func closeAndCommit() {
        SpeechService.shared.stop()
        dismiss()
        scheduleDeferredFlush(recordSession: false)
    }

    private func scheduleDeferredFlush(recordSession: Bool) {
        let outcomes = pendingOutcomes
        pendingOutcomes.removeAll()
        guard !outcomes.isEmpty || recordSession else { return }

        let now = Date()
        let title = studySet.title
        let total = questions.count
        let correct = correctCount
        let duration = max(1, Int(now.timeIntervalSince(sessionStart)))
        let ctx = modelContext

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(320))
            for entry in outcomes {
                FSRSEngine.applyQuizOutcome(isCorrect: entry.isCorrect, to: entry.card, now: now)
            }
            if recordSession && total > 0 {
                ctx.insert(
                    StudySession(
                        setTitle: title,
                        mode: .learn,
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

    private func flushPendingOutcomes(recordSession: Bool) {
        guard !pendingOutcomes.isEmpty || recordSession else { return }
        let now = Date()
        for entry in pendingOutcomes {
            FSRSEngine.applyQuizOutcome(isCorrect: entry.isCorrect, to: entry.card, now: now)
        }
        pendingOutcomes.removeAll()
        if recordSession && !questions.isEmpty {
            let duration = max(1, Int(now.timeIntervalSince(sessionStart)))
            modelContext.insert(
                StudySession(
                    setTitle: studySet.title,
                    mode: .learn,
                    totalCards: questions.count,
                    correctCards: correctCount,
                    durationSeconds: duration
                )
            )
        }
        try? modelContext.save()
        WidgetSnapshotStore.refreshSnapshot(context: modelContext)
    }
}
