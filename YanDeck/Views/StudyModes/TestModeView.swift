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
    @State private var starredWrongDone = false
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
            .yanPageBackground()
            .navigationTitle("綜合小考")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("關閉") { dismiss() }
                        .foregroundStyle(YanTheme.brandRose)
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
            .listRowBackground(YanTheme.cardSurface)

            Section("題型組合") {
                Toggle("是非題", isOn: $includeTrueFalse)
                    .disabled(cards.count < 2)
                Toggle("四選一選擇題", isOn: $includeMultipleChoice)
                    .disabled(cards.count < 2)
                Toggle("拼寫填充題", isOn: $includeWritten)
            }
            .listRowBackground(YanTheme.cardSurface)

            Section {
                Button("開始測驗") {
                    startExam()
                }
                .buttonStyle(YanPrimaryButtonStyle())
                .disabled(!includeTrueFalse && !includeMultipleChoice && !includeWritten)
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
        }
        .yanPageBackground()
    }

    private var examView: some View {
        List {
            ForEach(Array(questions.enumerated()), id: \.element.id) { index, q in
                Section("第 \(index + 1) 題 · \(kindLabel(q.kind))") {
                    questionPrompt(q)
                        .listRowBackground(YanTheme.cardSurface)
                    questionInput(q)
                        .listRowBackground(YanTheme.cardSurface)
                }
            }

            Section {
                Button("交卷批改") {
                    submitExam()
                }
                .buttonStyle(YanPrimaryButtonStyle())
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
        }
        .yanPageBackground()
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
                    .foregroundStyle(YanTheme.ink)
            }

            if q.kind == .trueFalse {
                Divider()
                Text("配對解釋是否正確？")
                    .font(.caption)
                    .foregroundStyle(YanTheme.mutedInk)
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
                        .foregroundStyle(YanTheme.ink)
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
                Button {
                    YanHaptics.selection()
                    answers[q.id] = .trueFalse(true)
                } label: {
                    Text("正確 (O)")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background(selected == true ? YanTheme.berrySuccess : YanTheme.softSurface)
                        .foregroundStyle(selected == true ? .white : YanTheme.ink)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)

                Button {
                    YanHaptics.selection()
                    answers[q.id] = .trueFalse(false)
                } label: {
                    Text("錯誤 (X)")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background(selected == false ? YanTheme.coralAlert : YanTheme.softSurface)
                        .foregroundStyle(selected == false ? .white : YanTheme.ink)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 4)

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
                        .foregroundStyle(YanTheme.ink)
                    Spacer()
                    Image(systemName: selectedID == option.id ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selectedID == option.id ? YanTheme.brandRose : YanTheme.mutedInk)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    YanHaptics.selection()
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
                        .foregroundStyle(res.scorePercentage >= 70 ? YanTheme.berrySuccess : YanTheme.apricotWarm)
                    Text("答對 \(res.correctCount) / \(res.totalCount) 題")
                        .font(.subheadline)
                        .foregroundStyle(YanTheme.mutedInk)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .listRowBackground(YanTheme.cardSurface)

                if !res.wrongCardIDs.isEmpty {
                    Button(starredWrongDone ? "已將錯題標記星號 ✓" : "將 \(res.wrongCardIDs.count) 張錯題標記星號 ⭐") {
                        starWrongCards(res.wrongCardIDs)
                        starredWrongDone = true
                    }
                    .buttonStyle(YanSecondaryButtonStyle(fillsWidth: true))
                    .disabled(starredWrongDone)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 4, trailing: 0))
                }

                Button("完成並返回") {
                    dismiss()
                }
                .buttonStyle(YanPrimaryButtonStyle())
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))

                Button("再考一次") {
                    hasStarted = false
                    result = nil
                    starredWrongDone = false
                }
                .buttonStyle(YanSecondaryButtonStyle(fillsWidth: true))
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 6, trailing: 0))
            }

            Section("作答檢討") {
                ForEach(res.items) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Image(systemName: item.isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundStyle(item.isCorrect ? YanTheme.berrySuccess : YanTheme.coralAlert)
                            Text(item.question.promptText.isEmpty ? "（圖片題目）" : item.question.promptText)
                                .font(.headline)
                                .foregroundStyle(YanTheme.ink)
                        }
                        Text("你的作答：\(item.userSummary)")
                            .font(.caption)
                            .foregroundStyle(item.isCorrect ? YanTheme.mutedInk : YanTheme.coralAlert)
                        if !item.isCorrect {
                            Text("正確答案：\(item.correctSummary)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(YanTheme.berrySuccess)
                        }
                    }
                    .padding(.vertical, 4)
                    .listRowBackground(YanTheme.cardSurface)
                }
            }
        }
        .yanPageBackground()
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
        starredWrongDone = false
        hasStarted = true
        sessionStart = Date()
    }

    private func submitExam() {
        let graded = QuizEngine.gradeTestExam(questions: questions, answers: answers)
        result = graded
        YanHaptics.success()

        let duration = max(1, Int(Date().timeIntervalSince(sessionStart)))
        let ctx = modelContext
        let targetCards = cards
        let title = studySet.title
        Task { @MainActor in
            await Task.yield()
            let now = Date()
            for item in graded.items {
                if let card = targetCards.first(where: { $0.id == item.question.cardID }) {
                    FSRSEngine.applyQuizOutcome(isCorrect: item.isCorrect, to: card, now: now)
                }
            }
            ctx.insert(
                StudySession(
                    setTitle: title,
                    mode: .test,
                    totalCards: graded.totalCount,
                    correctCards: graded.correctCount,
                    durationSeconds: duration
                )
            )
            try? ctx.save()
            WidgetSnapshotStore.refreshSnapshot(context: ctx)
        }
    }

    private func starWrongCards(_ ids: [UUID]) {
        let idSet = Set(ids)
        for card in cards where idSet.contains(card.id) {
            card.isStarred = true
        }
        YanHaptics.success()
        try? modelContext.save()
    }
}
