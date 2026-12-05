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
            if data.config.enabled {
                compBanner(data)
            } else {
                setupHint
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
            DayDetailCard(
                day: selected,
                onChangeShift: { showShiftPicker = true },
                onAddEvent: { editor = EditorTarget(event: store.newEvent(on: selected), isNew: true) },
                onEditEvent: { ev in editor = EditorTarget(event: ev, isNew: false) }
            )
            .frame(height: 190)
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
                Text("설정에서 교대 근무 시작일을 입력해 주세요")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(Color(.secondarySystemGroupedBackground), in: Capsule())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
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
        .padding(.horizontal, 12)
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
        let maxChips = rows >= 6 ? 2 : 3
        return VStack(spacing: 2) {
            ForEach(0..<rows, id: \.self) { r in
                HStack(spacing: 2) {
                    ForEach(0..<7, id: \.self) { c in
                        cell(data, day: DK.add(start, days: r * 7 + c), today: today, maxChips: maxChips)
                    }
                }
            }
        }
        .padding(.horizontal, 6)
        .frame(maxHeight: .infinity)
    }

    private func cell(_ data: AppData, day: Int, today: Int, maxChips: Int) -> some View {
        let evs = data.dayEvents(day)
        let chips = evs.prefix(maxChips).map { ev in
            CellChip(id: ev.id,
                     title: ev.title,
                     color: Color(hex: data.category(id: ev.categoryID)?.colorHex ?? "#8E99A8"),
                     block: ev.startMinutes == nil || ev.endDay > ev.startDay)
        }
        return DayCell(
            day: day,
            inMonth: DK.month(day) == month,
            isToday: day == today,
            isSelected: day == selected,
            isRed: data.isRedDay(day),
            shift: data.effectiveShift(on: day),
            chips: chips,
            overflow: max(0, evs.count - maxChips)
        )
        .onTapGesture {
            if DK.month(day) != month {
                year = DK.year(day)
                month = DK.month(day)
            }
            selected = day
        }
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
    let isRed: Bool
    let shift: ShiftType?
    let chips: [CellChip]
    let overflow: Int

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

            ForEach(chips) { chip in
                if chip.block {
                    Text(chip.title)
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .foregroundColor(.primary)
                        .padding(.horizontal, 3)
                        .padding(.vertical, 1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(chip.color.opacity(0.3), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                } else {
                    HStack(spacing: 2) {
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                            .fill(chip.color)
                            .frame(width: 2.5, height: 11)
                        Text(chip.title)
                            .font(.system(size: 9, weight: .medium, design: .rounded))
                            .lineLimit(1)
                            .foregroundColor(.primary)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 2)
                    .padding(.vertical, 1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            if overflow > 0 {
                Text(verbatim: "+\(overflow)")
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary)
                    .padding(.leading, 3)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 2)
        .padding(.vertical, 3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isSelected ? Color(.secondarySystemGroupedBackground) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(isSelected ? Color.primary.opacity(0.8) : Color.clear, lineWidth: 1.5)
        )
        .opacity(inMonth ? 1 : 0.35)
        .contentShape(Rectangle())
    }

    private var numberColor: Color {
        if isToday { return Color(.systemBackground) }
        return isRed ? Theme.red : Color.primary
    }
}
