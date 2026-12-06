import SwiftUI
import SwiftData

struct TestModeView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let studySet: StudySet
    let cards: [Flashcard]

    @State private var includeTrueFalse = true
    @State private var includeMultipleChoice = true
    @State private var includeWritten = true
    @State private var questionCount = 10

    @State private var questions: [TestExamQuestion] = []
    @State private var answers: [UUID: TestUserAnswer] = [:]
    @State private var result: TestExamResult?
    @State private var hasStarted = false
    @State private var sessionStart = Date()

    var body: some View {
        NavigationStack {
            Group {
                if cards.isEmpty {
                    ContentUnavailableView(
                        "尚無卡片",
                        systemImage: "doc.text.magnifyingglass",
                        description: Text("請先新增單字卡後再進行綜合小考。")
                    )
                } else if !hasStarted {
                    setupView
                } else if let result {
                    resultView(result)
                } else {
                    examView
                }
            }
            .navigationTitle("綜合小考")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("關閉") { dismiss() }
                }
            }
            .onAppear {
                questionCount = min(10, max(1, cards.count))
            }
        }
    }

    private var setupView: some View {
        Form {
            Section("題目數量") {
                Stepper("出題數：\(questionCount) 題（最多 \(cards.count) 題）", value: $questionCount, in: 1...max(1, cards.count))
            }

            Section("題型組合") {
                Toggle("是非題", isOn: $includeTrueFalse)
                    .disabled(cards.count < 2)
                Toggle("四選一選擇題", isOn: $includeMultipleChoice)
                    .disabled(cards.count < 2)
                Toggle("拼寫填充題", isOn: $includeWritten)
            }

            Section {
                Button("開始測驗") {
                    startExam()
                }
                .frame(maxWidth: .infinity)
                .font(.headline)
                .disabled(!includeTrueFalse && !includeMultipleChoice && !includeWritten)
            }
        }
    }

    private var examView: some View {
        List {
            ForEach(Array(questions.enumerated()), id: \.element.id) { index, q in
                Section("第 \(index + 1) 題 · \(kindLabel(q.kind))") {
                    questionPrompt(q)
                    questionInput(q)
                }
            }

            Section {
                Button("交卷批改") {
                    submitExam()
                }
                .frame(maxWidth: .infinity)
                .font(.headline)
            }
        }
    }

    @ViewBuilder
    private func questionPrompt(_ q: TestExamQuestion) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let imgFile = q.promptImageFile,
               let img = MediaStore.shared.loadImage(fileName: imgFile) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 130)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            if !q.promptText.isEmpty {
                Text(q.promptText)
                    .font(.headline)
            }

            if q.kind == .trueFalse {
                Divider()
                Text("配對解釋是否正確？")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let propImgFile = q.proposedAnswerImageFile,
                   let propImg = MediaStore.shared.loadImage(fileName: propImgFile) {
                    Image(uiImage: propImg)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 110)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                if let propText = q.proposedAnswerText, !propText.isEmpty {
                    Text(propText)
                        .font(.subheadline)
                }
            }
        }
    }

    @ViewBuilder
    private func questionInput(_ q: TestExamQuestion) -> some View {
        switch q.kind {
        case .trueFalse:
            let selected: Bool? = {
                if case let .trueFalse(val) = answers[q.id] { return val }
                return nil
            }()
            HStack(spacing: 12) {
                Button("正確 (O)") {
                    answers[q.id] = .trueFalse(true)
                }
                .buttonStyle(.borderedProminent)
                .tint(selected == true ? .green : .gray.opacity(0.4))

                Button("錯誤 (X)") {
                    answers[q.id] = .trueFalse(false)
                }
                .buttonStyle(.borderedProminent)
                .tint(selected == false ? .red : .gray.opacity(0.4))
            }

        case .multipleChoice:
            let selectedID: UUID? = {
                if case let .multipleChoice(id) = answers[q.id] { return id }
                return nil
            }()
            ForEach(q.options) { option in
                HStack {
                    if let imgFile = option.imageFile,
                       let thumb = MediaStore.shared.loadThumbnail(fileName: imgFile) {
                        Image(uiImage: thumb)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 36, height: 36)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    Text(option.text.isEmpty ? "（圖片選項）" : option.text)
                    Spacer()
                    Image(systemName: selectedID == option.id ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selectedID == option.id ? Color.accentColor : .secondary)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    answers[q.id] = .multipleChoice(option.id)
                }
            }

        case .written:
            let binding = Binding<String>(
                get: {
                    if case let .written(str) = answers[q.id] { return str }
                    return ""
                },
                set: { newValue in
                    answers[q.id] = .written(newValue)
                }
            )
            TextField("輸入正面詞彙...", text: binding)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
        }
    }

    private func resultView(_ res: TestExamResult) -> some View {
        List {
            Section {
                VStack(spacing: 8) {
                    Text("\(res.scorePercentage) 分")
                        .font(.system(size: 46, weight: .bold))
                        .foregroundStyle(res.scorePercentage >= 70 ? .green : .orange)
                    Text("答對 \(res.correctCount) / \(res.totalCount) 題")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)

                if !res.wrongCardIDs.isEmpty {
                    Button("將 \(res.wrongCardIDs.count) 張錯題全部標記星號 ⭐") {
                        starWrongCards(res.wrongCardIDs)
                    }
                }

                Button("再考一次") {
                    hasStarted = false
                    result = nil
                }
            }

            Section("作答檢討") {
                ForEach(res.items) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Image(systemName: item.isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundStyle(item.isCorrect ? .green : .red)
                            Text(item.question.promptText.isEmpty ? "（圖片題目）" : item.question.promptText)
                                .font(.headline)
                        }
                        Text("你的作答：\(item.userSummary)")
                            .font(.caption)
                            .foregroundStyle(item.isCorrect ? Color.secondary : Color.red)
                        if !item.isCorrect {
                            Text("正確答案：\(item.correctSummary)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.green)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private func kindLabel(_ kind: TestQuestionKind) -> String {
        switch kind {
        case .trueFalse: return "是非題"
        case .multipleChoice: return "選擇題"
        case .written: return "拼寫題"
        }
    }

    private func startExam() {
        let snapshots = cards.map(CardSnapshot.init)
        questions = QuizEngine.generateTestExam(
            cards: snapshots,
            questionCount: questionCount,
            includeTrueFalse: includeTrueFalse,
            includeMultipleChoice: includeMultipleChoice,
            includeWritten: includeWritten
        )
        answers = [:]
        result = nil
        hasStarted = true
        sessionStart = Date()
    }

    private func submitExam() {
        let graded = QuizEngine.gradeTestExam(questions: questions, answers: answers)
        result = graded
        let duration = max(1, Int(Date().timeIntervalSince(sessionStart)))
        modelContext.insert(
            StudySession(
                setTitle: studySet.title,
                mode: .test,
                totalCards: graded.totalCount,
                correctCards: graded.correctCount,
                durationSeconds: duration
            )
        )
        try? modelContext.save()
    }

    private func starWrongCards(_ ids: [UUID]) {
        let idSet = Set(ids)
        for card in cards where idSet.contains(card.id) {
            card.isStarred = true
        }
        try? modelContext.save()
    }
}
