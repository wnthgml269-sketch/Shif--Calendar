import SwiftUI

// MARK: 선택한 날의 상세 카드

struct DayDetailCard: View {
    @EnvironmentObject var store: AppStore
    let day: Int
    let onChangeShift: () -> Void
    let onAddEvent: () -> Void
    let onEditEvent: (CalEvent) -> Void

    var body: some View {
        let data = store.data
        let shift = data.effectiveShift(on: day)
        let overridden = data.overrideTypeID(on: day) != nil
        let events = data.dayEvents(day)

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(Fmt.dayTitle(day))
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                if let h = data.holidayName(day) {
                    Text(h)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundColor(Theme.red)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Theme.red.opacity(0.12), in: Capsule())
                }
                Spacer()
                Button(action: onAddEvent) {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(Color(.systemBackground))
                        .frame(width: 30, height: 30)
                        .background(Color.primary, in: Circle())
                }
            }

            Button(action: onChangeShift) {
                HStack(spacing: 8) {
                    Text("근무")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(.secondary)
                    if let s = shift {
                        ShiftTag(type: s, size: 13)
                    } else {
                        Text("없음")
                            .font(.system(size: 13, design: .rounded))
                            .foregroundColor(.secondary)
                    }
                    if overridden {
                        Text("직접 지정")
                            .font(.system(size: 11, design: .rounded))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Color(.systemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)

            ScrollView {
                VStack(spacing: 6) {
                    if events.isEmpty {
                        Text("일정이 없어요")
                            .font(.system(size: 13, design: .rounded))
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 2)
                    }
                    ForEach(events) { ev in
                        eventRow(ev, data)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .padding(.horizontal, 10)
        .padding(.bottom, 6)
    }

    private func eventRow(_ ev: CalEvent, _ data: AppData) -> some View {
        let cat = data.category(id: ev.categoryID)
        let color = Color(hex: cat?.colorHex ?? "#8E99A8")
        var parts = [String]()
        if let p = ev.periodLabel { parts.append(p) }
        if let t = ev.timeLabel(on: day) { parts.append(t) }
        if let r = ev.repeatLabel { parts.append("🔁 " + r) }
        parts.append(cat?.name ?? "분류 없음")
        let sub = parts.joined(separator: " · ")
        return Button { onEditEvent(ev) } label: {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(color)
                    .frame(width: 4, height: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(ev.title)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    Text(sub)
                        .font(.system(size: 12, design: .rounded))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer()
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: 근무 바꾸기

struct ShiftPickerSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let day: Int

    var body: some View {
        let data = store.data
        let current = data.overrideTypeID(on: day)
        let year = DK.year(day)
        let summary = data.compSummary(year: year, month: DK.month(day))
        let leaveTotal = data.leaveTotal(year: year)

        NavigationStack {
            List {
                Section {
                    Button {
                        store.setOverride(day: day, typeID: nil)
                        dismiss()
                    } label: {
                        HStack {
                            Text("교대 주기대로 (자동)").foregroundColor(.primary)
                            Spacer()
                            if current == nil { Image(systemName: "checkmark") }
                        }
                    }
                }
                Section {
                    ForEach(data.shiftTypes) { t in
                        Button {
                            store.setOverride(day: day, typeID: t.id)
                            dismiss()
                        } label: {
                            HStack {
                                ShiftTag(type: t, size: 15)
                                Spacer()
                                if current == t.id { Image(systemName: "checkmark") }
                            }
                        }
                    }
                } header: {
                    Text("직접 지정")
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        if data.config.enabled {
                            Text(verbatim: "\(DK.month(day))월 대휴: 발생 \(summary.earned)개 · 사용 \(summary.used)개 · 남음 \(summary.remaining)개")
                        }
                        if leaveTotal > 0 {
                            Text(verbatim: "\(year)년 연차: 총 \(Fmt.count(leaveTotal))개 · 남음 \(Fmt.count(data.leaveRemaining(year: year)))개 (반차는 0.5개)")
                        }
                    }
                }
            }
            .navigationTitle(Fmt.dayTitle(day))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("닫기") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: 일정 추가/수정

struct EventEditorSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    private let isNew: Bool
    @State private var draft: CalEvent
    @State private var startDate: Date
    @State private var endDate: Date
    @State private var hasTime: Bool
    @State private var startTime: Date
    @State private var endTime: Date
    @State private var hasUntil: Bool
    @State private var untilDate: Date
    @State private var appliedTitle: String = ""

    init(event: CalEvent, isNew: Bool) {
        self.isNew = isNew
        _draft = State(initialValue: event)
        _startDate = State(initialValue: DK.toDate(event.startDay))
        _endDate = State(initialValue: DK.toDate(event.endDay))
        _hasTime = State(initialValue: event.startMinutes != nil)
        let s = event.startMinutes ?? 9 * 60
        let e = event.endMinutes ?? min(s + 60, 23 * 60 + 59)
        _startTime = State(initialValue: Fmt.date(fromMinutes: s))
        _endTime = State(initialValue: Fmt.date(fromMinutes: e))
        _hasUntil = State(initialValue: event.repeatUntil != nil)
        _untilDate = State(initialValue: DK.toDate(event.repeatUntil ?? DK.add(event.startDay, days: 365)))
    }

    private var timeOrderWarning: Bool {
        guard hasTime, DK.fromDate(startDate) == DK.fromDate(endDate) else { return false }
        return Fmt.minutes(from: endTime) < Fmt.minutes(from: startTime)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("제목", text: $draft.title)
                }

                if !suggestions.isEmpty {
                    Section("추천 (자주 입력한 일정)") {
                        ForEach(suggestions) { sg in
                            Button {
                                apply(sg.event)
                            } label: {
                                suggestionRow(sg)
                            }
                        }
                    }
                }

                Section("분류") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(store.data.categories) { c in
                                chip(c)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }

                Section {
                    DatePicker("시작 날짜", selection: $startDate, displayedComponents: .date)
                    DatePicker("종료 날짜", selection: $endDate, in: startDate..., displayedComponents: .date)
                    Toggle("시간 지정", isOn: $hasTime)
                    if hasTime {
                        DatePicker("시작 시간", selection: $startTime, displayedComponents: .hourAndMinute)
                        DatePicker("종료 시간", selection: $endTime, displayedComponents: .hourAndMinute)
                    }
                } header: {
                    Text("날짜와 시간")
                } footer: {
                    if timeOrderWarning {
                        Text("같은 날이면 종료 시간이 시작 시간보다 빠를 수 없어요. 저장하면 시작 시간으로 맞춰져요.")
                    } else {
                        Text("여러 날 일정은 시작 날짜와 종료 날짜를 다르게 하면 돼요.")
                    }
                }

                Section {
                    Picker("반복", selection: repeatBinding) {
                        Text("안 함").tag("")
                        Text("매일").tag("daily")
                        Text("매주").tag("weekly")
                        Text("매월").tag("monthly")
                        Text("매년").tag("yearly")
                    }
                    if draft.repeatRule != nil {
                        Toggle("반복 종료일", isOn: $hasUntil)
                        if hasUntil {
                            DatePicker("종료일", selection: $untilDate, in: startDate..., displayedComponents: .date)
                        }
                    }
                    Picker("알림", selection: remindBinding) {
                        Text("없음").tag(-1)
                        Text(hasTime ? "정시" : "당일 오전 9시").tag(0)
                        if hasTime {
                            Text("10분 전").tag(10)
                            Text("30분 전").tag(30)
                            Text("1시간 전").tag(60)
                        }
                        Text(hasTime ? "하루 전" : "전날 오전 9시").tag(1440)
                    }
                } header: {
                    Text("반복과 알림")
                } footer: {
                    Text("알림은 앞으로 몇 주 안의 일정 위주로 예약돼요. 앱을 가끔 열어 주면 계속 갱신돼요.")
                }

                Section("메모") {
                    TextField("메모", text: $draft.memo, axis: .vertical)
                        .lineLimit(2...5)
                }

                if !isNew {
                    Section {
                        Button("일정 삭제", role: .destructive) {
                            store.deleteEvent(id: draft.id)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(isNew ? "새 일정" : "일정 수정")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: startDate) { _, newValue in
                if endDate < newValue { endDate = newValue }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("취소") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("저장") { save() }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.large])
    }

    // MARK: 자동완성

    private struct Suggestion: Identifiable {
        let event: CalEvent
        let count: Int
        var id: String { event.title }
    }

    /// 지금 입력 중인 글자가 들어간, 예전에 입력했던 일정들 (많이 쓴 순)
    private var suggestions: [Suggestion] {
        let q = draft.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty, draft.title != appliedTitle else { return [] }
        var groups = [String: [CalEvent]]()
        for e in store.data.events where e.id != draft.id {
            groups[e.title, default: []].append(e)
        }
        var out = [Suggestion]()
        for (title, list) in groups {
            guard title.lowercased().contains(q) else { continue }
            guard let latest = list.max(by: { $0.startDay < $1.startDay }) else { continue }
            out.append(Suggestion(event: latest, count: list.count))
        }
        out.sort { a, b in
            let ap = a.event.title.lowercased().hasPrefix(q)
            let bp = b.event.title.lowercased().hasPrefix(q)
            if ap != bp { return ap }
            if a.count != b.count { return a.count > b.count }
            return a.event.title < b.event.title
        }
        return Array(out.prefix(4))
    }

    private func suggestionRow(_ sg: Suggestion) -> some View {
        let e = sg.event
        let cat = store.data.category(id: e.categoryID)
        var parts = [String]()
        if let s = e.startMinutes {
            if let en = e.endMinutes {
                parts.append(Fmt.timeText(s) + "–" + Fmt.timeText(en))
            } else {
                parts.append(Fmt.timeText(s))
            }
        } else {
            parts.append("종일")
        }
        parts.append(cat?.name ?? "분류 없음")
        if sg.count > 1 { parts.append("\(sg.count)번") }
        return HStack(spacing: 10) {
            Circle().fill(Color(hex: cat?.colorHex ?? "#8E99A8")).frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 1) {
                Text(e.title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundColor(.primary)
                Text(parts.joined(separator: " · "))
                    .font(.system(size: 12, design: .rounded))
                    .foregroundColor(.secondary)
            }
            Spacer()
            Image(systemName: "arrow.up.left")
                .font(.system(size: 12))
                .foregroundColor(.secondary)
        }
    }

    /// 추천을 누르면 제목, 분류, 시간, 알림, 메모를 그대로 채웁니다. (날짜는 그대로)
    private func apply(_ e: CalEvent) {
        draft.title = e.title
        draft.categoryID = e.categoryID
        draft.remindMinutes = e.remindMinutes
        if draft.memo.isEmpty { draft.memo = e.memo }
        if let sm = e.startMinutes {
            hasTime = true
            startTime = Fmt.date(fromMinutes: sm)
            endTime = Fmt.date(fromMinutes: e.endMinutes ?? min(sm + 60, 23 * 60 + 59))
        } else {
            hasTime = false
        }
        appliedTitle = e.title
    }

    private var repeatBinding: Binding<String> {
        Binding<String>(
            get: { draft.repeatRule ?? "" },
            set: { draft.repeatRule = $0.isEmpty ? nil : $0 }
        )
    }

    private var remindBinding: Binding<Int> {
        Binding<Int>(
            get: { draft.remindMinutes ?? -1 },
            set: { draft.remindMinutes = $0 < 0 ? nil : $0 }
        )
    }

    private func chip(_ c: EventCategory) -> some View {
        let selected = draft.categoryID == c.id
        return Button {
            draft.categoryID = c.id
        } label: {
            HStack(spacing: 6) {
                Circle().fill(Color(hex: c.colorHex)).frame(width: 10, height: 10)
                Text(c.name)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundColor(.primary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(selected ? Color(hex: c.colorHex).opacity(0.22) : Color(.systemGroupedBackground), in: Capsule())
            .overlay(Capsule().stroke(selected ? Color(hex: c.colorHex) : Color.clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }

    private func save() {
        var e = draft
        e.title = e.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if e.title.isEmpty {
            e.title = store.data.category(id: e.categoryID)?.name ?? "일정"
        }
        let sd = DK.fromDate(startDate)
        var ed = DK.fromDate(endDate)
        if ed < sd { ed = sd }
        e.startDay = sd
        e.endDay = ed
        if hasTime {
            let sm = Fmt.minutes(from: startTime)
            var em = Fmt.minutes(from: endTime)
            if ed == sd && em < sm { em = sm }
            e.startMinutes = sm
            e.endMinutes = em
        } else {
            e.startMinutes = nil
            e.endMinutes = nil
        }
        if e.repeatRule != nil && hasUntil {
            e.repeatUntil = max(sd, DK.fromDate(untilDate))
        } else {
            e.repeatUntil = nil
        }
        if let r = e.remindMinutes, r > 0, r < 1440, !hasTime { e.remindMinutes = 0 }
        if e.remindMinutes != nil { Notifier.requestPermission() }
        store.upsert(e)
        dismiss()
    }
}
