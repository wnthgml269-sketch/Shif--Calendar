import SwiftUI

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


/// 한 줄(lane)의 조각들을 7칸 폭에 맞춰 늘어놓습니다.
struct WeekLaneRow: View {
    let row: [WeekSegment]
    let w: CGFloat

    private static func makeItems(_ row: [WeekSegment]) -> [LaneItem] {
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
        return items
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(WeekLaneRow.makeItems(row)) { it in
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
