import WidgetKit
import SwiftUI

struct YanDeckWidgetEntry: TimelineEntry {
    let date: Date
    let term: String
    let definition: String
    let setTitle: String
    let dueCount: Int
    let streakDays: Int
}

struct YanDeckWidgetProvider: TimelineProvider {
    private static let fallbackCards: [(String, String, String)] = [
        ("Ubiquitous", "無所不在的、普遍存在的", "YanDeck 每日單字"),
        ("Mitochondria", "粒線體（細胞的能量工廠）", "生物細胞與高頻單字"),
        ("Resilient", "有韌性的、能迅速復原的", "YanDeck 每日單字"),
        ("Ephemeral", "短暫的、轉瞬即逝的", "YanDeck 每日單字")
    ]

    func placeholder(in context: Context) -> YanDeckWidgetEntry {
        YanDeckWidgetEntry(
            date: Date(),
            term: "Ubiquitous",
            definition: "無所不在的、普遍存在的",
            setTitle: "YanDeck 每日單字",
            dueCount: 6,
            streakDays: 3
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (YanDeckWidgetEntry) -> Void) {
        completion(placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<YanDeckWidgetEntry>) -> Void) {
        let now = Date()
        let cards = Self.fallbackCards
        var entries: [YanDeckWidgetEntry] = []

        for offset in 0..<cards.count {
            let entryDate = Calendar.current.date(byAdding: .hour, value: offset * 2, to: now) ?? now
            let card = cards[offset]
            entries.append(
                YanDeckWidgetEntry(
                    date: entryDate,
                    term: card.0,
                    definition: card.1,
                    setTitle: card.2,
                    dueCount: 6,
                    streakDays: 1
                )
            )
        }

        let nextRefresh = Calendar.current.date(byAdding: .hour, value: cards.count * 2, to: now) ?? now
        completion(Timeline(entries: entries, policy: .after(nextRefresh)))
    }
}

struct YanDeckWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: YanDeckWidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("YanDeck", systemImage: "rectangle.stack.fill")
                    .font(.caption2.bold())
                    .foregroundStyle(Color.accentColor)
                Spacer()
                if family != .systemSmall {
                    Text("待複習 \(entry.dueCount) 卡")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.orange.opacity(0.16))
                        .foregroundStyle(.orange)
                        .clipShape(Capsule())
                }
            }

            Spacer(minLength: 2)

            Text(entry.term)
                .font(family == .systemSmall ? .headline.bold() : .title3.bold())
                .lineLimit(2)

            Text(entry.definition)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(family == .systemSmall ? 2 : 3)

            Spacer(minLength: 2)

            Text(entry.setTitle)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
        }
        .containerBackground(.fill.tertiary, for: .widget)
        .widgetURL(URL(string: "yandeck://study"))
    }
}

struct YanDeckDailyCardWidget: Widget {
    let kind = "YanDeckDailyCardWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: YanDeckWidgetProvider()) { entry in
            YanDeckWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("YanDeck 每日單字卡")
        .description("在 iPhone 主畫面快速複習今日單字卡，點擊直接進入複習。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct YanDeckWidgetBundle: WidgetBundle {
    var body: some Widget {
        YanDeckDailyCardWidget()
    }
}
