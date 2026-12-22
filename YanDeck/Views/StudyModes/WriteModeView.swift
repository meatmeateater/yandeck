import SwiftUI
import SwiftData

struct WriteModeView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let studySet: StudySet
    let cards: [Flashcard]

    @State private var writableCards: [CardSnapshot] = []
    @State private var currentIndex = 0
    @State private var userInput = ""
    @State private var showHint = false
    @State private var submittedResult: Bool?
    @State private var correctCount = 0
    @State private var skippedImageOnlyCount = 0
    @State private var pendingOutcomes: [(card: Flashcard, isCorrect: Bool)] = []
    @State private var isFinished = false
    @State private var sessionStart = Date()
    @FocusState private var isInputFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if writableCards.isEmpty {
                    ContentUnavailableView(
                        "沒有可拼寫的文字卡片",
                        systemImage: "keyboard",
                        description: Text("拼寫模式需要正面含有文字的卡片（純圖片卡會自動略過）。")
                    )
                } else if isFinished {
                    summaryView
                } else {
                    progressHeader
                    promptView
                    answerInputArea
                    Spacer()
                }
            }
            .padding()
            .background(YanTheme.canvasGradient.ignoresSafeArea())
            .navigationTitle("拼寫模式")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("結束") { closeAndCommit() }
                        .foregroundStyle(YanTheme.brandRose)
                }
            }
            .onAppear { startRound() }
            .onDisappear { scheduleDeferredFlush(recordSession: false) }
        }
    }

    private var progressHeader: some View {
        VStack(spacing: 6) {
            HStack {
                Text("第 \(currentIndex + 1) / \(writableCards.count) 題")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(YanTheme.ink)
                Spacer()
                Text("答對 \(correctCount)")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(YanTheme.berrySuccess)
            }
            ProgressView(value: Double(currentIndex), total: Double(max(writableCards.count, 1)))
                .tint(YanTheme.brandRose)
            if skippedImageOnlyCount > 0 {
                Text("已自動略過 \(skippedImageOnlyCount) 張無正面文字的純圖片卡")
                    .font(.caption2)
                    .foregroundStyle(YanTheme.mutedInk)
            }
        }
    }

    private var promptView: some View {
        let card = writableCards[currentIndex]
        return VStack(spacing: 12) {
            Text("請根據背面提示輸入正面詞彙")
                .font(.caption)
                .foregroundStyle(YanTheme.mutedInk)

            if let imgFile = card.backImageFile,
               let img = MediaStore.shared.loadImage(fileName: imgFile) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 150)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            if !card.trimmedDefinition.isEmpty {
                Text(card.trimmedDefinition)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(YanTheme.ink)
                    .multilineTextAlignment(.center)
            }

            if showHint {
                Text("提示：\(hintText(for: card.trimmedTerm))")
                    .font(.caption.monospaced())
                    .foregroundStyle(YanTheme.brandRose)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(YanTheme.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(YanTheme.border, lineWidth: 1))
    }

    private var answerInputArea: some View {
        let card = writableCards[currentIndex]
        return VStack(spacing: 12) {
            TextField("輸入答案...", text: $userInput)
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .focused($isInputFocused)
                .disabled(submittedResult != nil)
                .onSubmit {
                    if submittedResult == nil { checkAnswer() }
                }

            if let result = submittedResult {
                VStack(spacing: 12) {
                    HStack {
                        Image(systemName: result ? "checkmark.circle.fill" : "xmark.circle.fill")
                        Text(result ? "完全正確！" : "正確答案：\(card.trimmedTerm)")
                            .font(.headline)
                    }
                    .foregroundStyle(result ? YanTheme.berrySuccess : YanTheme.coralAlert)

                    HStack(spacing: 10) {
                        if !result {
                            Button("算我答對") {
                                YanHaptics.selection()
                                correctCount += 1
                                submittedResult = true
                            }
                            .buttonStyle(YanSecondaryButtonStyle())
                            .fixedSize(horizontal: true, vertical: false)
                        }

                        Button(currentIndex + 1 < writableCards.count ? "下一題" : "完成") {
                            advance()
                        }
                        .buttonStyle(YanPrimaryButtonStyle())
                    }
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background((result ? YanTheme.berrySuccess : YanTheme.coralAlert).opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else {
                HStack(spacing: 10) {
                    Button("提示字首") {
                        YanHaptics.selection()
                        showHint = true
                    }
                    .buttonStyle(YanSecondaryButtonStyle())
                    .fixedSize(horizontal: true, vertical: false)

                    Button("送出檢查") {
                        checkAnswer()
                    }
                    .buttonStyle(YanPrimaryButtonStyle())
                    .disabled(userInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private var summaryView: some View {
        VStack(spacing: 20) {
            Image(systemName: "pencil.and.outline")
                .font(.system(size: 54))
                .foregroundStyle(YanTheme.brandRose)
            Text("拼寫練習完成！")
                .font(.title.bold())
                .foregroundStyle(YanTheme.ink)
            Text("答對 \(correctCount) / \(writableCards.count) 題")
                .font(.title3)
                .foregroundStyle(YanTheme.mutedInk)
            Button("完成並返回") {
                closeAndCommit()
            }
            .buttonStyle(YanPrimaryButtonStyle())
            Button("再練一次") {
                startRound()
            }
            .buttonStyle(YanSecondaryButtonStyle(fillsWidth: true))
        }
        .padding()
    }

    private func startRound() {
        let snapshots = cards.map(CardSnapshot.init)
        let filtered = QuizEngine.filterWritableCards(snapshots)
        skippedImageOnlyCount = max(0, snapshots.count - filtered.count)
        writableCards = filtered.shuffled()
        currentIndex = 0
        userInput = ""
        showHint = false
        submittedResult = nil
        correctCount = 0
        pendingOutcomes = []
        isFinished = false
        sessionStart = Date()
        isInputFocused = true
    }

    private func hintText(for term: String) -> String {
        guard let first = term.first else { return "" }
        return "\(first)⋯（共 \(term.count) 字）"
    }

    private func checkAnswer() {
        let snapshot = writableCards[currentIndex]
        let ok = QuizEngine.evaluateWrittenAnswer(userAnswer: userInput, expectedTerm: snapshot.trimmedTerm)
        withAnimation(.snappy(duration: 0.16)) {
            submittedResult = ok
        }
        if let card = cards.first(where: { $0.id == snapshot.id }) {
            pendingOutcomes.append((card: card, isCorrect: ok))
        }
        if ok {
            YanHaptics.success()
            correctCount += 1
        } else {
            YanHaptics.warning()
        }
    }

    private func advance() {
        if currentIndex + 1 < writableCards.count {
            currentIndex += 1
            userInput = ""
            showHint = false
            submittedResult = nil
            isInputFocused = true
        } else {
            isFinished = true
            Task { @MainActor in
                await Task.yield()
                flushPendingOutcomes(recordSession: true)
            }
        }
    }

    private func closeAndCommit() {
        isInputFocused = false
        dismiss()
        scheduleDeferredFlush(recordSession: false)
    }

    private func scheduleDeferredFlush(recordSession: Bool) {
        let outcomes = pendingOutcomes
        pendingOutcomes.removeAll()
        guard !outcomes.isEmpty || recordSession else { return }

        let now = Date()
        let title = studySet.title
        let total = writableCards.count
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
                        mode: .write,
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
        if recordSession && !writableCards.isEmpty {
            let duration = max(1, Int(now.timeIntervalSince(sessionStart)))
            modelContext.insert(
                StudySession(
                    setTitle: studySet.title,
                    mode: .write,
                    totalCards: writableCards.count,
                    correctCards: correctCount,
                    durationSeconds: duration
                )
            )
        }
        try? modelContext.save()
        WidgetSnapshotStore.refreshSnapshot(context: modelContext)
    }
}
