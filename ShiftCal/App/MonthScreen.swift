import SwiftUI

struct EditorTarget: Identifiable {
    let event: CalEvent
    let isNew: Bool
    var id: String { event.id }
}

/// 달력 칸 안에 보이는 일정 한 줄
struct CellChip: Identifiable {
    let id: String
    let title: String
    let color: Color
    var block: Bool = true   // true: 하루종일/여러 날 → 색 칠하기, false: 시간 일정 → 왼쪽 색 줄
}

struct MonthScreen: View {
    @EnvironmentObject var store: AppStore

    @State private var year: Int
    @State private var month: Int
    @State private var selected: Int
    @State private var showSettings = false
    @State private var showStats = false
    @State private var showSearch = false
    @State private var paintMode = false
    @State private var paintType = ""          // 고른 근무 id, "__clear" = 주기대로 되돌리기
    @State private var staged: [Int: String] = [:]
    @State private var showShiftPicker = false
    @State private var showCompInfo = false
    @State private var editor: EditorTarget? = nil

    init() {
        let t = DK.today()
        _year = State(initialValue: DK.year(t))
        _month = State(initialValue: DK.month(t))
        _selected = State(initialValue: t)
    }

    var body: some View {
        let data = store.data
        VStack(spacing: 6) {
            header
            if paintMode {
                paintBar(data)
            } else {
                HStack(spacing: 6) {
                    if data.config.enabled {
                        compBanner(data)
                    } else {
                        setupHint
                    }
                    paintButton
                }
                .padding(.horizontal, 12)
            }
            VStack(spacing: 4) {
                weekdayHeader(data)
                grid(data)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 30).onEnded { v in
                    if v.translation.width < -60 {
                        moveMonth(1)
                    } else if v.translation.width > 60 {
                        moveMonth(-1)
                    }
                }
            )
            if !paintMode {
                DayDetailCard(
                    day: selected,
                    onChangeShift: { showShiftPicker = true },
                    onAddEvent: { editor = EditorTarget(event: store.newEvent(on: selected), isNew: true) },
                    onEditEvent: { ev in editor = EditorTarget(event: ev, isNew: false) }
                )
                .frame(height: 190)
            }
        }
        .padding(.top, 4)
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .sheet(isPresented: $showSettings) {
            SettingsView().environmentObject(store)
        }
        .sheet(isPresented: $showSearch) {
            SearchView { day in
                year = DK.year(day)
                month = DK.month(day)
                selected = day
            }
            .environmentObject(store)
        }
        .sheet(isPresented: $showStats) {
            StatsView(year: year, month: month).environmentObject(store)
        }
        .sheet(isPresented: $showShiftPicker) {
            ShiftPickerSheet(day: selected).environmentObject(store)
        }
        .sheet(item: $editor) { target in
            EventEditorSheet(event: target.event, isNew: target.isNew).environmentObject(store)
        }
    }

    // MARK: 머리글

    private var header: some View {
        HStack(spacing: 2) {
            Button { moveMonth(-1) } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 28, height: 36)
            }
            Text(verbatim: "\(year)년 \(month)월")
                .font(.system(size: 21, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Button { moveMonth(1) } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 28, height: 36)
            }
            Spacer(minLength: 4)
            Button { goToday() } label: {
                Text("오늘")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color(.secondarySystemGroupedBackground), in: Capsule())
            }
            Button { showSearch = true } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 32, height: 32)
                    .background(Color(.secondarySystemGroupedBackground), in: Circle())
            }
            Button { showStats = true } label: {
                Image(systemName: "chart.bar")
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 32, height: 32)
                    .background(Color(.secondarySystemGroupedBackground), in: Circle())
            }
            Button { showSettings = true } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 32, height: 32)
                    .background(Color(.secondarySystemGroupedBackground), in: Circle())
            }
        }
        .foregroundColor(.primary)
        .padding(.horizontal, 10)
    }

    private var setupHint: some View {
        Button { showSettings = true } label: {
            HStack {
                Image(systemName: "arrow.triangle.2.circlepath")
                Text("설정에서 교대 시작일 입력")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(Color(.secondarySystemGroupedBackground), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: 대휴 요약

    private func compBanner(_ data: AppData) -> some View {
        let s = data.compSummary(year: year, month: month)
        return Button { showCompInfo = true } label: {
            HStack(spacing: 10) {
                Text(verbatim: "\(month)월 대휴")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                Spacer()
                statChip("발생", s.earned, false)
                statChip("사용", s.used, false)
                statChip("남음", s.remaining, s.remaining < 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Color(.secondarySystemGroupedBackground), in: Capsule())
        }
        .buttonStyle(.plain)
        .alert("대휴 계산", isPresented: $showCompInfo) {
            Button("확인", role: .cancel) {}
        } message: {
            Text(verbatim: "기본 휴일 \(s.standardRest)일 (토·일·공휴일)\n− 내 OFF \(s.myOff)일\n= 대휴 \(s.earned)개")
        }
    }

    private func statChip(_ label: String, _ value: Int, _ warn: Bool) -> some View {
        HStack(spacing: 3) {
            Text(label)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundColor(.secondary)
            Text(verbatim: "\(value)")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundColor(warn ? Theme.red : Color.primary)
        }
    }

    // MARK: 달력

    private func weekdayHeader(_ data: AppData) -> some View {
        let start = data.weekStartsMonday ? 1 : 0
        return HStack(spacing: 2) {
            ForEach(0..<7, id: \.self) { i in
                let w = (start + i) % 7
                Text(DK.weekdayNames[w])
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundColor(w == 0 ? Theme.red : Color.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 6)
    }

    private func grid(_ data: AppData) -> some View {
        let weekStart = data.weekStartsMonday ? 1 : 0
        let first = DK.make(year, month, 1)
        let lead = (DK.weekday(first) - weekStart + 7) % 7
        let dim = DK.daysInMonth(year, month)
        let rows = (lead + dim + 6) / 7
        let start = DK.add(first, days: -lead)
        let today = DK.today()
        let maxLanes = rows >= 6 ? 2 : 3
        return VStack(spacing: 2) {
            ForEach(0..<rows, id: \.self) { r in
                weekRow(data, days: (0..<7).map { DK.add(start, days: r * 7 + $0) }, today: today, maxLanes: maxLanes)
            }
        }
        .padding(.horizontal, 6)
        .frame(maxHeight: .infinity)
    }

    /// 한 주: 날짜 칸들 위에, 여러 날 일정은 하나의 띠로 이어서 그립니다.
    private func weekRow(_ data: AppData, days: [Int], today: Int, maxLanes: Int) -> some View {
        let layout = WeekLayout.build(data, days: days, maxLanes: maxLanes)
        return GeometryReader { geo in
            let w = geo.size.width / 7
            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { c in
                        cell(data, day: days[c], today: today)
                            .frame(width: w)
                    }
                }
                VStack(spacing: 2) {
                    ForEach(Array(layout.rows.enumerated()), id: \.offset) { _, row in
                        WeekLaneRow(row: row, w: w)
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
                .padding(.top, 25)
                .allowsHitTesting(false)
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func shownShift(_ data: AppData, _ day: Int) -> ShiftType? {
        if let v = staged[day] {
            if v == "__clear" {
                return data.cycleTypeID(on: day).flatMap { data.shiftType(id: $0) }
            }
            return data.shiftType(id: v)
        }
        return data.effectiveShift(on: day)
    }

    private func cell(_ data: AppData, day: Int, today: Int) -> some View {
        DayCell(
            day: day,
            inMonth: DK.month(day) == month,
            isToday: day == today,
            isSelected: !paintMode && day == selected,
            isStaged: staged[day] != nil,
            isRed: data.isRedDay(day),
            shift: shownShift(data, day)
        )
        .onTapGesture {
            if paintMode {
                guard !paintType.isEmpty else { return }
                if staged[day] == paintType {
                    staged.removeValue(forKey: day)
                } else {
                    staged[day] = paintType
                }
                return
            }
            if DK.month(day) != month {
                year = DK.year(day)
                month = DK.month(day)
            }
            selected = day
        }
    }

    // MARK: 근무 한꺼번에 입력

    private var paintButton: some View {
        Button {
            paintMode = true
            paintType = ""
            staged = [:]
        } label: {
            Label("근무 입력", systemImage: "square.and.pencil")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Color(.secondarySystemGroupedBackground), in: Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize()
    }

    private func paintBar(_ data: AppData) -> some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(data.shiftTypes) { t in
                        paintChip(selected: paintType == t.id) {
                            paintType = t.id
                        } label: {
                            ShiftTag(type: t, size: 13)
                        }
                    }
                    paintChip(selected: paintType == "__clear") {
                        paintType = "__clear"
                    } label: {
                        Text("주기대로")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                    }
                }
                .padding(.horizontal, 2)
            }
            HStack(spacing: 8) {
                Text(paintType.isEmpty
                     ? "근무를 고른 뒤 날짜를 눌러 주세요"
                     : "날짜를 누르면 바뀌어요 · \(staged.count)일 선택")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                Spacer()
                Button("취소") {
                    paintMode = false
                    staged = [:]
                    paintType = ""
                }
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Color(.secondarySystemGroupedBackground), in: Capsule())
                Button("저장") {
                    savePaint()
                }
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundColor(Color(.systemBackground))
                .padding(.horizontal, 16)
                .padding(.vertical, 7)
                .background(Color.primary, in: Capsule())
            }
        }
        .foregroundColor(.primary)
        .padding(.horizontal, 12)
    }

    private func paintChip<L: View>(selected: Bool, action: @escaping () -> Void, @ViewBuilder label: () -> L) -> some View {
        Button(action: action) {
            label()
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color(.secondarySystemGroupedBackground), in: Capsule())
                .overlay(Capsule().stroke(selected ? Color.primary : Color.clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }

    private func savePaint() {
        var o = store.data.overrides
        for (d, v) in staged {
            if v == "__clear" {
                o.removeValue(forKey: String(d))
            } else {
                o[String(d)] = v
            }
        }
        store.data.overrides = o
        paintMode = false
        staged = [:]
        paintType = ""
    }

    // MARK: 동작

    private func moveMonth(_ delta: Int) {
        let r = DK.addMonths(year: year, month: month, delta: delta)
        year = r.0
        month = r.1
        let t = DK.today()
        if DK.year(t) == year && DK.month(t) == month {
            selected = t
        } else {
            selected = DK.make(year, month, 1)
        }
    }

    private func goToday() {
        let t = DK.today()
        year = DK.year(t)
        month = DK.month(t)
        selected = t
    }
}

/// 날짜 숫자(왼쪽) + 근무 표시(오른쪽) 한 줄, 그 아래에 일정 이름이 보이는 달력 칸
struct DayCell: View {
    let day: Int
    let inMonth: Bool
    let isToday: Bool
    let isSelected: Bool
    var isStaged: Bool = false
    let isRed: Bool
    let shift: ShiftType?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 1) {
                ZStack {
                    if isToday {
                        Circle().fill(Color.primary).frame(width: 19, height: 19)
                    }
                    Text(verbatim: "\(DK.day(day))")
                        .font(.system(size: 12, weight: isToday ? .bold : .medium, design: .rounded))
                        .foregroundColor(numberColor)
                }
                .frame(width: 19, height: 19)
                Spacer(minLength: 0)
                if let s = shift {
                    ShiftTag(type: s, size: 9)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 2)
        .padding(.vertical, 3)
        .padding(1)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isSelected ? Color(.secondarySystemGroupedBackground) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(isStaged ? Color.accentColor : (isSelected ? Color.primary.opacity(0.8) : Color.clear), lineWidth: 1.5)
        )
        .opacity(inMonth ? 1 : 0.35)
        .contentShape(Rectangle())
    }

    private var numberColor: Color {
        if isToday { return Color(.systemBackground) }
        return isRed ? Theme.red : Color.primary
    }
}
