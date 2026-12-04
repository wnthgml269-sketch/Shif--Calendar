import WidgetKit
import SwiftUI

// MARK: 데이터 공급

struct ShiftEntry: TimelineEntry {
    let date: Date
    let data: AppData
    var loaded: Bool = true
}

struct ShiftProvider: TimelineProvider {
    func placeholder(in context: Context) -> ShiftEntry {
        ShiftEntry(date: Date(), data: AppData.makeDefault(), loaded: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (ShiftEntry) -> Void) {
        let d = Persistence.load()
        completion(ShiftEntry(date: Date(), data: d ?? AppData.makeDefault(), loaded: d != nil))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ShiftEntry>) -> Void) {
        let loadedData = Persistence.load()
        let data = loadedData ?? AppData.makeDefault()
        let now = Date()
        let cal = Calendar.current
        let nextMidnight = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)) ?? now.addingTimeInterval(3600)
        // 한 번 더 일찍 새로고침해서 연결이 늦게 잡히는 경우에도 곧 표시되게 합니다.
        let retry = loadedData == nil ? now.addingTimeInterval(15 * 60) : nextMidnight
        completion(Timeline(entries: [ShiftEntry(date: now, data: data, loaded: loadedData != nil)], policy: .after(min(retry, nextMidnight))))
    }
}

// MARK: 공통 조각

enum WidgetText {
    /// 작은 위젯 아래 한 줄: 일정 → 공휴일 → 대휴 순으로 보여줍니다.
    static func footer(_ data: AppData, _ day: Int) -> String {
        if let ev = data.dayEvents(day).first {
            let more = data.dayEvents(day).count - 1
            return more > 0 ? "\(ev.title) 외 \(more)" : ev.title
        }
        if let h = data.holidayName(day) { return h }
        if data.config.enabled {
            let s = data.compSummary(year: DK.year(day), month: DK.month(day))
            return "대휴 남음 \(s.remaining)"
        }
        return "일정 없음"
    }
}

struct MiniPill: View {
    let type: ShiftType
    var size: CGFloat = 10

    var body: some View {
        Text(type.name)
            .font(.system(size: size, weight: .bold, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundColor(Theme.textColor(onHex: type.colorHex))
            .padding(.vertical, 2)
            .frame(maxWidth: .infinity)
            .background(Color(hex: type.colorHex), in: Capsule())
    }
}

// MARK: 작은 위젯

struct SmallView: View {
    let entry: ShiftEntry

    var body: some View {
        let data = entry.data
        let today = DK.fromDate(entry.date)
        let shift = data.effectiveShift(on: today)

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text(verbatim: "\(DK.month(today))/\(DK.day(today))")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                Text(DK.weekdayNames[DK.weekday(today)])
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundColor(data.isRedDay(today) ? Theme.red : Color.secondary)
                Spacer()
            }

            if let s = shift {
                Text(s.name)
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .foregroundColor(Theme.textColor(onHex: s.colorHex))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(hex: s.colorHex), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            } else {
                Text("근무 없음")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }

            Text(WidgetText.footer(data, today))
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundColor(.secondary)
                .lineLimit(1)
        }
    }
}

// MARK: 중간 위젯 (오늘부터 7일)

struct MediumView: View {
    let entry: ShiftEntry

    var body: some View {
        let data = entry.data
        let today = DK.fromDate(entry.date)
        let events = data.dayEvents(today)

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(verbatim: "\(DK.month(today))월 \(DK.day(today))일 \(DK.weekdayNames[DK.weekday(today)])")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(data.isRedDay(today) ? Theme.red : Color.primary)
                if let h = data.holidayName(today) {
                    Text(h)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundColor(Theme.red)
                }
                Spacer()
                if let s = data.effectiveShift(on: today) {
                    Text(s.name)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundColor(Theme.textColor(onHex: s.colorHex))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 2)
                        .background(Color(hex: s.colorHex), in: Capsule())
                }
                if data.config.enabled {
                    let s = data.compSummary(year: DK.year(today), month: DK.month(today))
                    Text(verbatim: "대휴 남음 \(s.remaining)")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundColor(.secondary)
                }
            }

            HStack(spacing: 3) {
                ForEach(0..<7, id: \.self) { i in
                    let d = DK.add(today, days: i)
                    VStack(spacing: 3) {
                        Text(DK.weekdayNames[DK.weekday(d)])
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundColor(data.isRedDay(d) ? Theme.red : Color.secondary)
                        Text(verbatim: "\(DK.day(d))")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundColor(data.isRedDay(d) ? Theme.red : Color.primary)
                        if let s = data.effectiveShift(on: d) {
                            MiniPill(type: s)
                        } else {
                            Color.clear.frame(height: 16)
                        }
                    }
                    .padding(.vertical, 5)
                    .padding(.horizontal, 2)
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(i == 0 ? Color(.secondarySystemBackground) : Color.clear)
                    )
                }
            }

            if events.isEmpty {
                Text("오늘 일정 없음")
                    .font(.system(size: 12, design: .rounded))
                    .foregroundColor(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(events.prefix(2)) { ev in
                        HStack(spacing: 6) {
                            Circle()
                                .fill(Color(hex: data.category(id: ev.categoryID)?.colorHex ?? "#8E99A8"))
                                .frame(width: 7, height: 7)
                            Text(ev.title)
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .lineLimit(1)
                            if let label = ev.timeLabel(on: today) {
                                Text(label)
                                    .font(.system(size: 11, design: .rounded))
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: 큰 위젯 (한 달)

struct LargeView: View {
    let entry: ShiftEntry

    var body: some View {
        let data = entry.data
        let today = DK.fromDate(entry.date)
        let y = DK.year(today)
        let m = DK.month(today)
        let weekStart = data.weekStartsMonday ? 1 : 0
        let first = DK.make(y, m, 1)
        let lead = (DK.weekday(first) - weekStart + 7) % 7
        let rows = (lead + DK.daysInMonth(y, m) + 6) / 7
        let start = DK.add(first, days: -lead)

        VStack(spacing: 4) {
            HStack {
                Text(verbatim: "\(y)년 \(m)월")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                Spacer()
                if data.config.enabled {
                    let s = data.compSummary(year: y, month: m)
                    Text(verbatim: "대휴 남음 \(s.remaining)")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundColor(.secondary)
                }
            }

            HStack(spacing: 2) {
                ForEach(0..<7, id: \.self) { i in
                    let w = (weekStart + i) % 7
                    Text(DK.weekdayNames[w])
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundColor(w == 0 ? Theme.red : Color.secondary)
                        .frame(maxWidth: .infinity)
                }
            }

            ForEach(0..<rows, id: \.self) { r in
                HStack(spacing: 2) {
                    ForEach(0..<7, id: \.self) { c in
                        let d = DK.add(start, days: r * 7 + c)
                        LargeCell(
                            day: d,
                            inMonth: DK.month(d) == m,
                            isToday: d == today,
                            isRed: data.isRedDay(d),
                            shift: data.effectiveShift(on: d),
                            hasEvent: !data.dayEvents(d).isEmpty
                        )
                    }
                }
            }
        }
    }
}

struct LargeCell: View {
    let day: Int
    let inMonth: Bool
    let isToday: Bool
    let isRed: Bool
    let shift: ShiftType?
    let hasEvent: Bool

    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                if isToday {
                    Circle().fill(Color.primary).frame(width: 20, height: 20)
                }
                Text(verbatim: "\(DK.day(day))")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundColor(isToday ? Color(.systemBackground) : (isRed ? Theme.red : Color.primary))
            }
            .frame(height: 20)

            if let s = shift {
                MiniPill(type: s, size: 9)
                    .padding(.horizontal, 1)
            } else {
                Color.clear.frame(height: 14)
            }

            Circle()
                .fill(hasEvent ? Color.secondary : Color.clear)
                .frame(width: 4, height: 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .opacity(inMonth ? 1 : 0.3)
    }
}

// MARK: 잠금화면 위젯

struct LockInlineView: View {
    let entry: ShiftEntry
    var body: some View {
        let today = DK.fromDate(entry.date)
        let name = entry.data.effectiveShift(on: today)?.name ?? "근무 없음"
        Text(verbatim: "\(DK.month(today))/\(DK.day(today)) \(name)")
    }
}

struct LockCircularView: View {
    let entry: ShiftEntry
    var body: some View {
        let today = DK.fromDate(entry.date)
        let name = entry.data.effectiveShift(on: today)?.name ?? "-"
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Text(verbatim: "\(DK.day(today))")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                Text(name)
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
            }
            .padding(2)
        }
    }
}

struct LockRectangularView: View {
    let entry: ShiftEntry
    var body: some View {
        let data = entry.data
        let today = DK.fromDate(entry.date)
        let tomorrow = DK.add(today, days: 1)
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 6) {
                Text(data.effectiveShift(on: today)?.name ?? "근무 없음")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                Text(verbatim: "\(DK.month(today))/\(DK.day(today)) \(DK.weekdayNames[DK.weekday(today)])")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            Text(WidgetText.footer(data, today))
                .font(.system(size: 12, design: .rounded))
                .lineLimit(1)
            Text(verbatim: "내일 " + (data.effectiveShift(on: tomorrow)?.name ?? "근무 없음"))
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: 위젯 본체

struct ShiftWidgetView: View {
    @Environment(\.widgetFamily) var family
    let entry: ShiftEntry

    var body: some View {
        switch family {
        case .systemMedium:
            withHint(MediumView(entry: entry))
        case .systemLarge:
            withHint(LargeView(entry: entry))
        case .accessoryInline:
            LockInlineView(entry: entry)
        case .accessoryCircular:
            LockCircularView(entry: entry)
        case .accessoryRectangular:
            LockRectangularView(entry: entry)
        default:
            withHint(SmallView(entry: entry))
        }
    }

    /// 앱 데이터를 아직 못 읽었을 때 알려줍니다.
    @ViewBuilder
    private func withHint<V: View>(_ content: V) -> some View {
        if entry.loaded {
            content
        } else {
            VStack(spacing: 6) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 20))
                Text("앱을 한 번 열어주세요")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                Text("설정 → 위젯 연결 상태에서 확인할 수 있어요")
                    .font(.system(size: 10, design: .rounded))
                    .multilineTextAlignment(.center)
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

@main
struct ShiftCalWidget: Widget {
    let kind = "ShiftCalWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ShiftProvider()) { entry in
            ShiftWidgetView(entry: entry)
                .containerBackground(Color(.systemBackground), for: .widget)
        }
        .configurationDisplayName("Shift Log")
        .description("오늘의 근무와 일정을 홈 화면과 잠금화면에서 확인하세요.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge,
                            .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}
