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

        VStack(alignment: .leading, spacing: 10) {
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
                        ShiftPill(type: s, fontSize: 12)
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
                .padding(.vertical, 8)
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
                            .padding(.vertical, 4)
                    }
                    ForEach(events) { ev in
                        eventRow(ev, data)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .padding(.horizontal, 10)
        .padding(.bottom, 6)
    }

    private func eventRow(_ ev: CalEvent, _ data: AppData) -> some View {
        let cat = data.category(id: ev.categoryID)
        let color = Color(hex: cat?.colorHex ?? "#8E99A8")
        var sub = ""
        if let m = ev.minutes { sub = Fmt.timeText(m) + " · " }
        sub += cat?.name ?? "분류 없음"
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
        let summary = data.compSummary(year: DK.year(day), month: DK.month(day))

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
                                ShiftPill(type: t, fontSize: 14)
                                Spacer()
                                if current == t.id { Image(systemName: "checkmark") }
                            }
                        }
                    }
                } header: {
                    Text("직접 지정")
                } footer: {
                    if data.config.enabled {
                        Text(verbatim: "\(DK.month(day))월 대휴: 발생 \(summary.earned)개 · 사용 \(summary.used)개 · 남음 \(summary.remaining)개")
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
    @State private var date: Date
    @State private var hasTime: Bool
    @State private var time: Date

    init(event: CalEvent, isNew: Bool) {
        self.isNew = isNew
        _draft = State(initialValue: event)
        _date = State(initialValue: DK.toDate(event.day))
        _hasTime = State(initialValue: event.minutes != nil)
        _time = State(initialValue: Fmt.date(fromMinutes: event.minutes ?? 9 * 60))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("제목", text: $draft.title)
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
                    DatePicker("날짜", selection: $date, displayedComponents: .date)
                    Toggle("시간 지정", isOn: $hasTime)
                    if hasTime {
                        DatePicker("시간", selection: $time, displayedComponents: .hourAndMinute)
                    }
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
        e.day = DK.fromDate(date)
        e.minutes = hasTime ? Fmt.minutes(from: time) : nil
        store.upsert(e)
        dismiss()
    }
}
