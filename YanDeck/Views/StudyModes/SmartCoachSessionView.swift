import SwiftUI
import SwiftData

struct SmartCoachSessionView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let targetStudySet: StudySet?
    let showDismissButton: Bool
    let selectedTab: Binding<Int>?

    @State private var fetchedAllCards: [Flashcard] = []
    @State private var tasks: [CoachTask] = []
    @State private var dailySummary: DailyQueueResult?
    @State private var currentIndex = 0
    @State private var selectedOptionID: UUID?
    @State private var writtenInput = ""
    @State private var writtenOutcome: Bool?
    @State private var showAnswerReveal = false
    @State private var revealAudioWordPeek = false
    @State private var correctCount = 0
    @State private var completedCount = 0
    @State private var pendingRatings: [(card: Flashcard, rating: SRSRating)] = []
    @State private var sessionRecorded = false
    @State private var smoothedMessage: String?
    @State private var usePureFlipMode = false
    @State private var sessionStart = Date()

    @State private var speechService = SpeechService.shared

    enum ExerciseStyle {
        case occlusionGuessOne(OcclusionRect)
        case dualCodingChoice(MultipleChoiceQuestion)
        case clozeChoice(ClozePrompt, MultipleChoiceQuestion)
        case listeningChoice(MultipleChoiceQuestion)
        case clozeWrite(ClozePrompt)
        case activeWrite
        case recallFlip
    }

    struct CoachTask: Identifiable {
        let id = UUID()
        let card: Flashcard
        let style: ExerciseStyle
        let stageBadge: String
    }

    init(
        targetStudySet: StudySet? = nil,
        showDismissButton: Bool = false,
        selectedTab: Binding<Int>? = nil
    ) {
        self.targetStudySet = targetStudySet
        self.showDismissButton = showDismissButton
        self.selectedTab = selectedTab
    }

    var body: some View {
        Group {
            if usePureFlipMode {
                SRSReviewView(
                    targetStudySet: targetStudySet,
                    showDismissButton: showDismissButton,
                    onSwitchToCoach: {
                        usePureFlipMode = false
                        loadCoachQueue()
                    }
                )
            } else {
                NavigationStack {
                    VStack(spacing: 14) {
                        if tasks.isEmpty {
                            emptyCompletedView
                        } else if currentIndex >= tasks.count {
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
                            headerBar
                            activeTaskView(tasks[currentIndex])
                        }
                    }
                    .padding()
                    .background(YanTheme.canvasGradient.ignoresSafeArea())
                    .navigationTitle(targetStudySet?.title ?? "今日智慧複習")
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
                        ToolbarItem(placement: .topBarTrailing) {
                            Button {
                                speechService.stop()
                                scheduleDeferredCommit()
                                usePureFlipMode = true
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "rectangle.2.swap")
                                        .font(.caption.weight(.semibold))
                                    Text("純翻卡")
                                        .font(.caption.weight(.semibold))
                                }
                                .foregroundStyle(YanTheme.brandRose)
                                .padding(.horizontal, 6)
                            }
                            .accessibilityLabel("切換為純翻卡 FSRS 模式")
                        }
                    }
                    .onAppear {
                        loadCoachQueue()
                    }
                    .onDisappear {
                        speechService.stop()
                        scheduleDeferredCommit()
                    }
                }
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
                loadCoachQueue()
            }
            .buttonStyle(YanPagePillButtonStyle(isHighlighted: true, highlightColor: YanTheme.apricotWarm))
        }
        .padding(10)
        .background(YanTheme.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(YanTheme.apricotWarm.opacity(0.4), lineWidth: 1))
    }

    private var headerBar: some View {
        VStack(spacing: 6) {
            HStack {
                Text("第 \(currentIndex + 1) / \(tasks.count) 題")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(YanTheme.ink)
                Spacer()
                if let dailySummary {
                    Text("到期 \(dailySummary.dueReviews.count) · 新詞 \(dailySummary.newCardsForToday.count)")
                        .font(.caption)
                        .foregroundStyle(YanTheme.mutedInk)
                }
            }
            ProgressView(value: Double(currentIndex), total: Double(max(tasks.count, 1)))
                .tint(YanTheme.brandRose)
        }
    }

    @ViewBuilder
    private func activeTaskView(_ task: CoachTask) -> some View {
        VStack(spacing: 14) {
            HStack {
                Text(task.stageBadge)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(YanTheme.softSurface)
                    .foregroundStyle(YanTheme.brandRose)
                    .clipShape(Capsule())
                Spacer()
                if !task.card.phoneticOrMorphology.isEmpty {
                    Text(task.card.phoneticOrMorphology)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(YanTheme.mauveAccent)
                        .lineLimit(1)
                }
            }

            switch task.style {
            case .occlusionGuessOne(let rect):
                occlusionTaskBody(card: task.card, targetRect: rect)

            case .dualCodingChoice(let mc):
                choiceTaskBody(card: task.card, question: mc, headline: task.card.term, subPrompt: nil, hideWordInitially: false)

            case .clozeChoice(let cloze, let mc):
                choiceTaskBody(card: task.card, question: mc, headline: cloze.maskedSentence, subPrompt: cloze.posHint.isEmpty ? "多益語境填空" : "多益語境填空 · \(cloze.posHint)", hideWordInitially: false)

            case .listeningChoice(let mc):
                choiceTaskBody(card: task.card, question: mc, headline: task.card.term, subPrompt: "聽音辨義 · 先聽發音選出正確解釋", hideWordInitially: true)

            case .clozeWrite(let cloze):
                writtenTaskBody(
                    card: task.card,
                    prompt: cloze.maskedSentence,
                    expected: cloze.answerInSentence,
                    hint: "\(task.card.definition)  \(cloze.posHint)"
                )

            case .activeWrite:
                writtenTaskBody(
                    card: task.card,
                    prompt: task.card.definition,
                    expected: task.card.term,
                    hint: task.card.phoneticOrMorphology.isEmpty ? nil : task.card.phoneticOrMorphology
                )

            case .recallFlip:
                recallFlipTaskBody(card: task.card)
            }
        }
    }

    @ViewBuilder
    private func occlusionTaskBody(card: Flashcard, targetRect: OcclusionRect) -> some View {
        VStack(spacing: 12) {
            Text("解剖圖部位指認（Hide All, Guess One）")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(YanTheme.ink)

            if let file = card.frontImageFile, let img = MediaStore.shared.loadImage(fileName: file) {
                let aspect = max(img.size.width, 1) / max(img.size.height, 1)
                OccludedImageView(
                    image: img,
                    occlusions: card.occlusions,
                    revealAll: showAnswerReveal,
                    focusedOcclusionID: targetRect.id
                )
                .aspectRatio(aspect, contentMode: .fit)
                .frame(maxHeight: 260)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(YanTheme.border, lineWidth: 1)
                )
            }

            if showAnswerReveal {
                VStack(spacing: 6) {
                    Text(targetRect.label.isEmpty ? card.definition : "目標構造：\(targetRect.label)")
                        .font(.headline)
                        .foregroundStyle(YanTheme.berrySuccess)
                    if !card.definition.isEmpty {
                        Text(card.definition)
                            .font(.caption)
                            .foregroundStyle(YanTheme.mutedInk)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity)
                .background(YanTheme.cardSurface)
                .clipShape(RoundedRectangle(cornerRadius: 14))

                fsrsRatingRow(for: card)
            } else {
                Spacer()
                Button("揭曉金色目標部位") {
                    YanHaptics.flip()
                    withAnimation { showAnswerReveal = true }
                }
                .buttonStyle(YanPrimaryButtonStyle())
            }
        }
    }

    @ViewBuilder
    private func choiceTaskBody(
        card: Flashcard,
        question: MultipleChoiceQuestion,
        headline: String,
        subPrompt: String?,
        hideWordInitially: Bool
    ) -> some View {
        VStack(spacing: 12) {
            VStack(spacing: 10) {
                if let subPrompt {
                    Text(subPrompt)
                        .font(.caption)
                        .foregroundStyle(YanTheme.mutedInk)
                }

                if let file = card.frontImageFile, let img = MediaStore.shared.loadImage(fileName: file), !hideWordInitially {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 145)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                HStack(spacing: 6) {
                    if !hideWordInitially || revealAudioWordPeek || selectedOptionID != nil {
                        Text(headline)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(YanTheme.ink)
                            .multilineTextAlignment(.center)
                    } else {
                        Button("點此偷看單字") {
                            revealAudioWordPeek = true
                        }
                        .buttonStyle(YanSecondaryButtonStyle())
                    }

                    if !card.term.isEmpty {
                        YanHitIconButton {
                            speechService.speak(card.term, languageCode: card.studySet?.frontLang ?? "en-US", slow: false)
                        } label: {
                            Image(systemName: "speaker.wave.2.circle.fill")
                                .font(.title3)
                                .foregroundStyle(YanTheme.brandRose)
                        }
                        YanHitIconButton {
                            speechService.speak(card.term, languageCode: card.studySet?.frontLang ?? "en-US", slow: true)
                        } label: {
                            Image(systemName: "tortoise.fill")
                                .font(.subheadline)
                                .foregroundStyle(YanTheme.mauveAccent)
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(YanTheme.cardSurface)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(YanTheme.border, lineWidth: 1))
            .onAppear {
                if hideWordInitially && !card.term.isEmpty {
                    speechService.speak(card.term, languageCode: card.studySet?.frontLang ?? "en-US", slow: false)
                }
            }

            ViewThatFits(in: .vertical) {
                choiceOptionsStack(card: card, question: question)
                ScrollView {
                    choiceOptionsStack(card: card, question: question)
                }
            }

            if selectedOptionID != nil {
                Button(currentIndex + 1 < tasks.count ? "繼續下一題" : "完成今日練習") {
                    advanceTask()
                }
                .buttonStyle(YanPrimaryButtonStyle())
            }
        }
    }

    private func choiceOptionsStack(card: Flashcard, question: MultipleChoiceQuestion) -> some View {
        VStack(spacing: 8) {
            ForEach(question.options) { option in
                let isAnswered = selectedOptionID != nil
                let isSelected = selectedOptionID == option.id
                let isCorrect = option.id == question.correctOptionID

                Button {
                    guard selectedOptionID == nil else { return }
                    withAnimation(.snappy(duration: 0.16)) {
                        selectedOptionID = option.id
                    }
                    pendingRatings.append((card: card, rating: isCorrect ? .good : .again))
                    if isCorrect {
                        YanHaptics.success()
                        correctCount += 1
                    } else {
                        YanHaptics.warning()
                    }
                } label: {
                    HStack(spacing: 10) {
                        Text(option.text.isEmpty ? "（圖片選項）" : option.text)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(YanTheme.ink)
                            .multilineTextAlignment(.leading)
                        Spacer()
                        if isAnswered && isCorrect {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(YanTheme.berrySuccess)
                                .transition(.scale.combined(with: .opacity))
                        } else if isAnswered && isSelected && !isCorrect {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(YanTheme.coralAlert)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity)
                    .background(
                        !isAnswered ? YanTheme.cardSurface :
                        isCorrect ? YanTheme.berrySuccess.opacity(0.16) :
                        isSelected ? YanTheme.coralAlert.opacity(0.16) : YanTheme.cardSurface
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(
                                !isAnswered ? YanTheme.border :
                                isCorrect ? YanTheme.berrySuccess :
                                isSelected ? YanTheme.coralAlert : YanTheme.border,
                                lineWidth: 1.5
                            )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(YanOptionChoiceButtonStyle())
            }
        }
    }

    @ViewBuilder
    private func writtenTaskBody(
        card: Flashcard,
        prompt: String,
        expected: String,
        hint: String?
    ) -> some View {
        VStack(spacing: 14) {
            VStack(spacing: 10) {
                if let file = card.frontImageFile, let img = MediaStore.shared.loadImage(fileName: file) {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 130)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                Text(prompt)
                    .font(.headline)
                    .foregroundStyle(YanTheme.ink)
                    .multilineTextAlignment(.center)
                if let hint, !hint.isEmpty {
                    Text(hint)
                        .font(.caption)
                        .foregroundStyle(YanTheme.mutedInk)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(YanTheme.cardSurface)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(YanTheme.border, lineWidth: 1))

            TextField("請輸入英文拼寫...", text: $writtenInput)
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .disabled(writtenOutcome != nil)

            if let ok = writtenOutcome {
                VStack(spacing: 10) {
                    Text(ok ? "拼寫正確！" : "正確拼法：\(expected)")
                        .font(.headline)
                        .foregroundStyle(ok ? YanTheme.berrySuccess : YanTheme.coralAlert)
                    Button(currentIndex + 1 < tasks.count ? "繼續下一題" : "完成今日練習") {
                        advanceTask()
                    }
                    .buttonStyle(YanPrimaryButtonStyle())
                }
            } else {
                HStack(spacing: 10) {
                    Button("字首提示") {
                        let first = expected.prefix(1)
                        writtenInput = "\(first)"
                    }
                    .buttonStyle(YanSecondaryButtonStyle())
                    .fixedSize(horizontal: true, vertical: false)

                    Button("送出檢查") {
                        let ok = QuizEngine.evaluateWrittenAnswer(userAnswer: writtenInput, expectedTerm: expected)
                        withAnimation(.snappy(duration: 0.16)) {
                            writtenOutcome = ok
                        }
                        pendingRatings.append((card: card, rating: ok ? .good : .again))
                        if ok {
                            YanHaptics.success()
                            correctCount += 1
                        } else {
                            YanHaptics.warning()
                        }
                    }
                    .buttonStyle(YanPrimaryButtonStyle())
                    .disabled(writtenInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            Spacer()
        }
    }

    @ViewBuilder
    private func recallFlipTaskBody(card: Flashcard) -> some View {
        VStack(spacing: 14) {
            VStack(spacing: 12) {
                if let file = card.frontImageFile, let img = MediaStore.shared.loadImage(fileName: file) {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 160)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                Text(card.term.isEmpty ? "（圖片卡片）" : card.term)
                    .font(.title2.bold())
                    .foregroundStyle(YanTheme.ink)
                    .multilineTextAlignment(.center)

                if showAnswerReveal {
                    Divider()
                    Text(card.definition)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(YanTheme.berrySuccess)
                        .multilineTextAlignment(.center)
                    if !card.notes.isEmpty {
                        Text(card.notes)
                            .font(.caption)
                            .foregroundStyle(YanTheme.mutedInk)
                            .multilineTextAlignment(.center)
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(YanTheme.cardSurface)
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(YanTheme.border, lineWidth: 1))

            if showAnswerReveal {
                fsrsRatingRow(for: card)
            } else {
                Button("顯示答案並評估") {
                    YanHaptics.flip()
                    withAnimation { showAnswerReveal = true }
                }
                .buttonStyle(YanPrimaryButtonStyle())
            }
        }
    }

    private func fsrsRatingRow(for card: Flashcard) -> some View {
        let state = FSRSState(card: card)
        return HStack(spacing: 8) {
            ForEach(SRSRating.allCases) { rating in
                Button {
                    YanHaptics.selection()
                    pendingRatings.append((card: card, rating: rating))
                    if rating == .good || rating == .easy {
                        correctCount += 1
                    }
                    advanceTask()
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
                    .background(ratingColor(rating).opacity(0.16))
                    .foregroundStyle(ratingColor(rating))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(ratingColor(rating).opacity(0.35), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func ratingColor(_ rating: SRSRating) -> Color {
        switch rating {
        case .again: return YanTheme.coralAlert
        case .hard: return YanTheme.apricotWarm
        case .good: return YanTheme.brandRose
        case .easy: return YanTheme.mauveAccent
        }
    }

    private var emptyCompletedView: some View {
        VStack(spacing: 16) {
            ContentUnavailableView(
                "今日 5 分鐘智慧練習已達標！",
                systemImage: "sparkles",
                description: Text("FSRS 今日到期卡與新詞限額皆已完成，讓大腦休息鞏固長期記憶。若想繼續練習，可額外加練新詞或返回學習集。")
            )
            if showDismissButton {
                Button("完成並返回學習集") {
                    closeAndCommit()
                }
                .buttonStyle(YanPrimaryButtonStyle())
            } else if let selectedTab {
                Button("返回學習集首頁") {
                    scheduleDeferredCommit()
                    selectedTab.wrappedValue = 0
                }
                .buttonStyle(YanPrimaryButtonStyle())
            }

            Button("額外加練 10 張新詞") {
                loadCoachQueue(extraNewBonus: 10)
            }
            .buttonStyle(YanSecondaryButtonStyle(fillsWidth: true))
        }
    }

    private var finishedView: some View {
        VStack(spacing: 18) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 56))
                .foregroundStyle(YanTheme.berrySuccess)
            Text("今日智慧練習完成！")
                .font(.title.bold())
                .foregroundStyle(YanTheme.ink)
            Text("完成 \(completedCount) 題主動提取 · 答對 \(correctCount) 題")
                .font(.subheadline)
                .foregroundStyle(YanTheme.mutedInk)
            if showDismissButton {
                Button("完成並返回學習集") {
                    closeAndCommit()
                }
                .buttonStyle(YanPrimaryButtonStyle())
            } else if let selectedTab {
                Button("返回學習集首頁") {
                    scheduleDeferredCommit()
                    selectedTab.wrappedValue = 0
                }
                .buttonStyle(YanPrimaryButtonStyle())
            }

            Button("額外加練 10 張") {
                loadCoachQueue(extraNewBonus: 10)
            }
            .buttonStyle(YanSecondaryButtonStyle(fillsWidth: true))
        }
        .padding()
    }

    private func loadCoachQueue(extraNewBonus: Int = 0) {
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
        var queueCards = result.combinedQueue

        if extraNewBonus > 0 && queueCards.isEmpty {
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
            queueCards = bonusList
            result = DailyQueueResult(
                dueReviews: [],
                newCardsForToday: bonusList,
                remainingNewPoolCount: max(0, source.count - bonusList.count),
                overdueCount: 0,
                dailyNewLimit: result.dailyNewLimit + extraNewBonus
            )
        }

        dailySummary = result

        let queueSnapshots = queueCards.map(CardSnapshot.init)
        let poolSnapshots = source.map(CardSnapshot.init)
        let mcLookup = Dictionary(
            uniqueKeysWithValues: QuizEngine.generateMultipleChoice(
                targets: queueSnapshots,
                distractorPool: poolSnapshots,
                direction: .frontToBack
            ).map { ($0.cardID, $0) }
        )

        tasks = queueCards.map { card in
            buildTask(for: card, mcLookup: mcLookup)
        }
        currentIndex = 0
        resetPerTaskState()
        correctCount = 0
        completedCount = 0
        pendingRatings = []
        sessionRecorded = false
        sessionStart = Date()
    }

    private func buildTask(for card: Flashcard, mcLookup: [UUID: MultipleChoiceQuestion]) -> CoachTask {
        let state = FSRSState(card: card)
        let mcQuestion = mcLookup[card.id]

        if !card.occlusions.isEmpty, card.frontImageFile != nil, let rect = card.occlusions.randomElement() {
            return CoachTask(card: card, style: .occlusionGuessOne(rect), stageBadge: "解剖遮罩指認")
        }

        if state.isNewCard {
            if let mcQuestion {
                return CoachTask(card: card, style: .dualCodingChoice(mcQuestion), stageBadge: "新詞初見")
            }
            return CoachTask(card: card, style: .recallFlip, stageBadge: "新詞初見")
        }

        let cloze = ClozeSentenceEngine.makeCloze(term: card.term, sentence: card.notes)

        if state.stability < 7.0 {
            if let cloze, let mcQuestion {
                let clozeMC = replaceChoiceOptionsWithClozeAnswerIfNeeded(cloze: cloze, baseMC: mcQuestion, allCards: fetchedAllCards)
                return CoachTask(card: card, style: .clozeChoice(cloze, clozeMC), stageBadge: "語境填空強化")
            }
            if let mcQuestion, !card.term.isEmpty {
                return CoachTask(card: card, style: .listeningChoice(mcQuestion), stageBadge: "聽音辨義")
            }
            return CoachTask(card: card, style: .recallFlip, stageBadge: "記憶強化")
        }

        if let cloze {
            return CoachTask(card: card, style: .clozeWrite(cloze), stageBadge: "語境拼寫鞏固")
        }
        if !card.term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return CoachTask(card: card, style: .activeWrite, stageBadge: "拼寫鞏固")
        }
        return CoachTask(card: card, style: .recallFlip, stageBadge: "長期記憶檢核")
    }

    private func replaceChoiceOptionsWithClozeAnswerIfNeeded(
        cloze: ClozePrompt,
        baseMC: MultipleChoiceQuestion,
        allCards: [Flashcard]
    ) -> MultipleChoiceQuestion {
        let otherTerms = allCards
            .filter { $0.id != baseMC.cardID && !$0.term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .shuffled()
            .prefix(3)
            .map { MultipleChoiceOption(id: $0.id, text: $0.term, imageFile: nil) }

        guard otherTerms.count >= 1 else { return baseMC }
        let targetOption = MultipleChoiceOption(id: baseMC.cardID, text: cloze.answerInSentence, imageFile: nil)
        let pool = ([targetOption] + otherTerms).shuffled()
        return MultipleChoiceQuestion(
            id: baseMC.id,
            cardID: baseMC.cardID,
            promptText: cloze.maskedSentence,
            promptImageFile: nil,
            options: pool,
            correctOptionID: baseMC.cardID
        )
    }

    private func advanceTask() {
        speechService.stop()
        completedCount += 1
        currentIndex += 1
        resetPerTaskState()

        if currentIndex >= tasks.count && completedCount > 0 {
            YanHaptics.success()
            Task { @MainActor in
                await Task.yield()
                commitSessionIfNeeded(recordSession: true)
            }
        }
    }

    private func closeAndCommit() {
        speechService.stop()
        dismiss()
        scheduleDeferredCommit()
    }

    private func scheduleDeferredCommit() {
        guard !pendingRatings.isEmpty || (!sessionRecorded && completedCount > 0) else {
            return
        }
        let ratingsSnapshot = pendingRatings
        pendingRatings.removeAll()
        let shouldRecord = !sessionRecorded && completedCount > 0
        if shouldRecord {
            sessionRecorded = true
        }
        let total = completedCount
        let correct = correctCount
        let title = targetStudySet?.title ?? "每日智慧練習"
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
                        mode: .smartCoach,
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

    private func commitSessionIfNeeded(recordSession: Bool = true) {
        guard !pendingRatings.isEmpty || (recordSession && !sessionRecorded && completedCount > 0) else {
            return
        }
        let now = Date()
        for entry in pendingRatings {
            FSRSEngine.apply(rating: entry.rating, to: entry.card, now: now)
        }
        pendingRatings.removeAll()

        if recordSession && !sessionRecorded && completedCount > 0 {
            sessionRecorded = true
            let duration = max(1, Int(now.timeIntervalSince(sessionStart)))
            modelContext.insert(
                StudySession(
                    setTitle: targetStudySet?.title ?? "每日智慧練習",
                    mode: .smartCoach,
                    totalCards: completedCount,
                    correctCards: correctCount,
                    durationSeconds: duration
                )
            )
        }
        try? modelContext.save()
        WidgetSnapshotStore.refreshSnapshot(context: modelContext)
    }

    private func resetPerTaskState() {
        selectedOptionID = nil
        writtenInput = ""
        writtenOutcome = nil
        showAnswerReveal = false
        revealAudioWordPeek = false
    }
}
