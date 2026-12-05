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
        ShiftTag(type: type, size: size)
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
                    .foregroundColor(Color.primary.opacity(0.85))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(hex: s.colorHex).opacity(0.38), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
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

// MARK: 중간 위젯 (이번 주 한눈에)

struct WeekSegment: Identifiable {
    let id: String
    let start: Int      // 시작 칸 (0~6)
    let span: Int       // 걸친 칸 수
    let title: String
    let color: Color
    let block: Bool     // 하루종일/여러 날 → 색 띠, 아니면 왼쪽 색 줄
    let minutes: Int
}

enum WeekLayout {
    /// 한 주의 일정을 줄(lane)에 배치합니다. 반환: 줄별 조각들, 칸별로 못 보여준 개수
    static func build(_ data: AppData, days: [Int], maxLanes: Int) -> (rows: [[WeekSegment]], hidden: [Int]) {
        var segs = [WeekSegment]()
        for ev in data.events {
            let span = max(0, DK.ordinal(ev.endDay) - DK.ordinal(ev.startDay))
            let block = ev.startMinutes == nil || span > 0
            let color = Color(hex: data.category(id: ev.categoryID)?.colorHex ?? "#8E99A8")
            var c = 0
            while c < 7 {
                if ev.occurs(on: days[c]) {
                    var e = c
                    if block {
                        while e + 1 < 7 && ev.occurs(on: days[e + 1]) { e += 1 }
                    }
                    segs.append(WeekSegment(id: "\(ev.id)-\(c)", start: c, span: e - c + 1,
                                            title: ev.title, color: color, block: block,
                                            minutes: ev.startMinutes ?? -1))
                    c = e + 1
                } else {
                    c += 1
                }
            }
        }
        segs.sort { a, b in
            if a.block != b.block { return a.block }
            if a.span != b.span { return a.span > b.span }
            if a.start != b.start { return a.start < b.start }
            if a.minutes != b.minutes { return a.minutes < b.minutes }
            return a.title < b.title
        }

        var occupied = [[Bool]](repeating: [Bool](repeating: false, count: 7), count: maxLanes)
        var rows = [[WeekSegment]](repeating: [], count: maxLanes)
        var hidden = [Int](repeating: 0, count: 7)
        for s in segs {
            let range = s.start..<(s.start + s.span)
            var placed = -1
            for lane in 0..<maxLanes {
                if !range.contains(where: { occupied[lane][$0] }) {
                    placed = lane
                    break
                }
            }
            if placed < 0 {
                for k in range { hidden[k] += 1 }
            } else {
                for k in range { occupied[placed][k] = true }
                rows[placed].append(s)
            }
        }
        while let last = rows.last, last.isEmpty { rows.removeLast() }
        return (rows, hidden)
    }
}

struct LaneItem: Identifiable {
    let id: String
    let seg: WeekSegment?
    let cols: Int
}

struct WeekSegmentView: View {
    let seg: WeekSegment

    var body: some View {
        if seg.block {
            Text(seg.title)
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .foregroundColor(.primary)
                .padding(.horizontal, 3)
                .frame(maxWidth: .infinity, minHeight: 13, maxHeight: 13, alignment: .leading)
                .background(seg.color.opacity(0.3), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                .padding(.horizontal, 1)
        } else {
            HStack(spacing: 2) {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(seg.color)
                    .frame(width: 2.5, height: 11)
                Text(seg.title)
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .lineLimit(1)
                    .foregroundColor(.primary)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 13, maxHeight: 13, alignment: .leading)
            .padding(.horizontal, 2)
        }
    }
}

struct MediumView: View {
    let entry: ShiftEntry

    var body: some View {
        let data = entry.data
        let today = DK.fromDate(entry.date)
        let weekStart = data.weekStartsMonday ? 1 : 0
        let lead = (DK.weekday(today) - weekStart + 7) % 7
        let first = DK.add(today, days: -lead)
        let days = (0..<7).map { DK.add(first, days: $0) }
        let layout = WeekLayout.build(data, days: days, maxLanes: 3)

        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(verbatim: "\(DK.month(today))월")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                if let h = data.holidayName(today) {
                    Text(h)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundColor(Theme.red)
                }
                Spacer()
                if data.config.enabled {
                    let s = data.compSummary(year: DK.year(today), month: DK.month(today))
                    Text(verbatim: "대휴 남음 \(s.remaining)")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundColor(.secondary)
                }
            }

            GeometryReader { geo in
                let w = geo.size.width / 7
                ZStack(alignment: .topLeading) {
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { i in
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(days[i] == today ? Color(.secondarySystemBackground) : Color.clear)
                                .frame(width: w)
                        }
                    }

                    VStack(spacing: 2) {
                        HStack(spacing: 0) {
                            ForEach(0..<7, id: \.self) { i in
                                let d = days[i]
                                VStack(spacing: 1) {
                                    Text(DK.weekdayNames[DK.weekday(d)])
                                        .font(.system(size: 10, weight: .medium, design: .rounded))
                                        .foregroundColor(data.isRedDay(d) ? Theme.red : Color.secondary)
                                    Text(verbatim: "\(DK.day(d))")
                                        .font(.system(size: 14, weight: .bold, design: .rounded))
                                        .foregroundColor(data.isRedDay(d) ? Theme.red : Color.primary)
                                    if let sh = data.effectiveShift(on: d) {
                                        ShiftTag(type: sh, size: 9)
                                    } else {
                                        Color.clear.frame(height: 13)
                                    }
                                }
                                .frame(width: w)
                                .padding(.top, 3)
                            }
                        }

                        ForEach(Array(layout.rows.enumerated()), id: \.offset) { _, row in
                            laneRow(row, w: w)
                        }

                        if layout.hidden.contains(where: { $0 > 0 }) {
                            HStack(spacing: 0) {
                                ForEach(0..<7, id: \.self) { i in
                                    Text(layout.hidden[i] > 0 ? "+\(layout.hidden[i])" : "")
                                        .font(.system(size: 9, weight: .medium, design: .rounded))
                                        .foregroundColor(.secondary)
                                        .frame(width: w, height: 10)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func laneRow(_ row: [WeekSegment], w: CGFloat) -> some View {
        let sorted = row.sorted { $0.start < $1.start }
        var items = [LaneItem]()
        var cursor = 0
        for s in sorted {
            if s.start > cursor {
                items.append(LaneItem(id: "gap-\(cursor)", seg: nil, cols: s.start - cursor))
            }
            items.append(LaneItem(id: s.id, seg: s, cols: s.span))
            cursor = s.start + s.span
        }
        if cursor < 7 {
            items.append(LaneItem(id: "gap-\(cursor)", seg: nil, cols: 7 - cursor))
        }
        return HStack(spacing: 0) {
            ForEach(items) { it in
                if let seg = it.seg {
                    WeekSegmentView(seg: seg).frame(width: w * CGFloat(it.cols))
                } else {
                    Color.clear.frame(width: w * CGFloat(it.cols), height: 13)
                }
            }
        }
        .frame(height: 13)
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
