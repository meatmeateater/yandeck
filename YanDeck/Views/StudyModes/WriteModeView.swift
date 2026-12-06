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
            .navigationTitle("拼寫模式")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("結束") { dismiss() }
                }
            }
            .onAppear { startRound() }
        }
    }

    private var progressHeader: some View {
        VStack(spacing: 6) {
            HStack {
                Text("第 \(currentIndex + 1) / \(writableCards.count) 題")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("答對 \(correctCount)")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.green)
            }
            ProgressView(value: Double(currentIndex), total: Double(max(writableCards.count, 1)))
            if skippedImageOnlyCount > 0 {
                Text("已自動略過 \(skippedImageOnlyCount) 張無正面文字的純圖片卡")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var promptView: some View {
        let card = writableCards[currentIndex]
        return VStack(spacing: 12) {
            Text("請根據背面提示輸入正面詞彙")
                .font(.caption)
                .foregroundStyle(.secondary)

            if let imgFile = card.backImageFile,
               let img = MediaStore.shared.loadImage(fileName: imgFile) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 150)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            if !card.trimmedDefinition.isEmpty {
                Text(card.trimmedDefinition)
                    .font(.title3.weight(.bold))
                    .multilineTextAlignment(.center)
            }

            if showHint {
                Text("提示：\(hintText(for: card.trimmedTerm))")
                    .font(.caption.monospaced())
                    .foregroundStyle(Color.accentColor)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18))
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
                VStack(spacing: 10) {
                    HStack {
                        Image(systemName: result ? "checkmark.circle.fill" : "xmark.circle.fill")
                        Text(result ? "完全正確！" : "正確答案：\(card.trimmedTerm)")
                            .font(.headline)
                    }
                    .foregroundStyle(result ? .green : .red)

                    HStack(spacing: 12) {
                        if !result {
                            Button("覆判：我答對了") {
                                correctCount += 1
                                submittedResult = true
                            }
                            .buttonStyle(.bordered)
                        }

                        Button(currentIndex + 1 < writableCards.count ? "下一題" : "完成") {
                            advance()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background((result ? Color.green : Color.red).opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 14))
            } else {
                HStack(spacing: 12) {
                    Button("提示字首") {
                        showHint = true
                    }
                    .buttonStyle(.bordered)

                    Button("送出檢查") {
                        checkAnswer()
                    }
                    .buttonStyle(.borderedProminent)
                    .frame(maxWidth: .infinity)
                    .disabled(userInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private var summaryView: some View {
        VStack(spacing: 20) {
            Image(systemName: "pencil.and.outline")
                .font(.system(size: 54))
                .foregroundStyle(Color.accentColor)
            Text("拼寫練習完成！")
                .font(.title.bold())
            Text("答對 \(correctCount) / \(writableCards.count) 題")
                .font(.title3)
                .foregroundStyle(.secondary)
            Button("再練一次") {
                startRound()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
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
        isFinished = false
        sessionStart = Date()
        isInputFocused = true
    }

    private func hintText(for term: String) -> String {
        guard let first = term.first else { return "" }
        return "\(first)⋯（共 \(term.count) 字）"
    }

    private func checkAnswer() {
        let expected = writableCards[currentIndex].trimmedTerm
        let ok = QuizEngine.evaluateWrittenAnswer(userAnswer: userInput, expectedTerm: expected)
        submittedResult = ok
        if ok { correctCount += 1 }
    }

    private func advance() {
        if currentIndex + 1 < writableCards.count {
            currentIndex += 1
            userInput = ""
            showHint = false
            submittedResult = nil
            isInputFocused = true
        } else {
            let duration = max(1, Int(Date().timeIntervalSince(sessionStart)))
            modelContext.insert(
                StudySession(
                    setTitle: studySet.title,
                    mode: .write,
                    totalCards: writableCards.count,
                    correctCards: correctCount,
                    durationSeconds: duration
                )
            )
            try? modelContext.save()
            isFinished = true
        }
    }
}
