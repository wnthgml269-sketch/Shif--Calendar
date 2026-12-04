import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var showImporter = false
    @State private var message: String? = nil

    private var shiftReminderBinding: Binding<Bool> {
        Binding<Bool>(
            get: { store.data.shiftReminder },
            set: { on in
                store.data.shiftReminder = on
                if on { Notifier.requestPermission() }
            }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("보기") {
                    Picker("한 주의 시작", selection: $store.data.weekStartsMonday) {
                        Text("일요일").tag(false)
                        Text("월요일").tag(true)
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    Toggle("교대 근무 표시", isOn: $store.data.config.enabled)
                    NavigationLink("교대 주기 설정") { CycleSetupView() }
                } header: {
                    Text("교대 근무")
                } footer: {
                    Text(cycleSummary)
                }

                Section("편집") {
                    NavigationLink("근무 종류 (이름·색)") { ShiftTypesEditor() }
                    NavigationLink("일정 분류 (이름·색)") { CategoriesEditor() }
                    NavigationLink("공휴일 직접 추가") { CustomHolidaysView() }
                }

                Section {
                    Toggle("전날 저녁 8시에 '내일 근무' 알림", isOn: shiftReminderBinding)
                } header: {
                    Text("알림")
                } footer: {
                    Text("일정별 알림은 일정을 만들 때 '반복과 알림'에서 정해요. 알림이 안 오면 아이폰 설정 → 알림 → Shift Log 에서 허용해 주세요.")
                }

                Section {
                    HStack {
                        Text("시급")
                        Spacer()
                        TextField("0", value: $store.data.hourlyWage, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 120)
                        Text("원")
                    }
                    HStack {
                        Text("야간 가산율")
                        Spacer()
                        TextField("50", value: $store.data.nightPremiumPercent, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                        Text("%")
                    }
                } header: {
                    Text("야간수당 예상")
                } footer: {
                    Text("시급을 입력하면 통계 화면에 '예상 야간 가산수당'이 나와요. (야간 시간 × 시급 × 가산율) 실제 급여와 다를 수 있는 참고용 숫자예요.")
                }

                Section {
                    Text(Persistence.sharingStatus)
                        .font(.system(size: 13, design: .rounded))
                        .foregroundColor(.secondary)
                } header: {
                    Text("위젯 연결 상태")
                }

                Section {
                    ShareLink(item: Persistence.fileURL) {
                        Label("백업 파일 내보내기", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        showImporter = true
                    } label: {
                        Label("백업 파일에서 복원", systemImage: "square.and.arrow.down")
                    }
                } header: {
                    Text("데이터")
                } footer: {
                    Text("앱을 지웠다가 다시 설치하기 전에는 꼭 백업을 내보내 두세요. 공휴일 기본 데이터: \(KoreanHolidays.supportedYears)년")
                }
            }
            .navigationTitle("설정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("완료") { dismiss() }.fontWeight(.semibold)
                }
            }
            .onAppear { Persistence.save(store.data) }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
                handleImport(result)
            }
            .alert("알림", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("확인", role: .cancel) {}
            } message: {
                Text(message ?? "")
            }
        }
    }

    private var cycleSummary: String {
        let d = store.data
        let names = d.config.pattern.map { block -> String in
            let n = d.shiftType(id: block.typeID)?.name ?? "?"
            return "\(n) \(block.days)"
        }
        return names.joined(separator: " → ") + "  (\(d.cycleLength)일 주기)"
    }

    private func handleImport(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        if let raw = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(AppData.self, from: raw) {
            store.data = decoded
            message = "복원했어요."
        } else {
            message = "파일을 읽지 못했어요."
        }
    }
}

// MARK: 교대 주기 설정

struct CycleSetupView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var date: Date = Date()
    @State private var blockIndex: Int = 0
    @State private var nth: Int = 1
    @State private var pattern: [CycleBlock] = AppData.makeDefault().config.pattern

    var body: some View {
        let data = store.data
        Form {
            Section {
                DatePicker("기준 날짜", selection: $date, displayedComponents: .date)
                Picker("그날의 근무", selection: $blockIndex) {
                    ForEach(pattern.indices, id: \.self) { i in
                        Text(label(i, data)).tag(i)
                    }
                }
                Stepper(value: $nth, in: 1...max(1, blockDays)) {
                    Text(verbatim: "\(nth)일째")
                }
            } header: {
                Text("기준 입력")
            } footer: {
                Text("예) 오늘이 GY 3일째라면 → 기준 날짜: 오늘, 그날의 근무: GY, 3일째. 입력하면 앞뒤 모든 날이 주기대로 자동으로 채워져요.")
            }

            Section("주기 구성 (일수)") {
                ForEach(pattern.indices, id: \.self) { i in
                    Stepper(value: $pattern[i].days, in: 1...30) {
                        HStack {
                            Text(label(i, data))
                            Spacer()
                            Text(verbatim: "\(pattern[i].days)일").foregroundColor(.secondary)
                        }
                    }
                }
            }

            Section("미리보기 (기준 날짜부터 14일)") {
                Text(previewText(data))
                    .font(.system(size: 13, design: .rounded))
            }

            Section {
                Button {
                    save()
                } label: {
                    Text("저장하고 적용")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .navigationTitle("교대 주기 설정")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { load() }
        .onChange(of: blockIndex) { _, _ in clampNth() }
        .onChange(of: pattern) { _, _ in clampNth() }
    }

    private var blockDays: Int {
        pattern.indices.contains(blockIndex) ? pattern[blockIndex].days : 1
    }

    private func clampNth() {
        if nth > blockDays { nth = blockDays }
        if nth < 1 { nth = 1 }
    }

    private var offsetValue: Int {
        var acc = 0
        for i in 0..<min(blockIndex, pattern.count) { acc += pattern[i].days }
        return acc + (nth - 1)
    }

    private func label(_ i: Int, _ data: AppData) -> String {
        guard pattern.indices.contains(i) else { return "" }
        let t = data.shiftType(id: pattern[i].typeID)
        let name = t?.name ?? "?"
        if let t = t, t.kind == .off, i > 0 {
            let prev = data.shiftType(id: pattern[i - 1].typeID)?.name ?? ""
            return "\(name) (\(prev) 다음)"
        }
        return name
    }

    private func load() {
        pattern = store.data.config.pattern
        date = DK.toDate(DK.today())
        blockIndex = 0
        nth = 1
        guard store.data.config.enabled, let pos = store.data.cyclePosition(on: DK.today()) else { return }
        var acc = 0
        for (i, b) in pattern.enumerated() {
            if pos < acc + b.days {
                blockIndex = i
                nth = pos - acc + 1
                break
            }
            acc += b.days
        }
    }

    private func previewText(_ data: AppData) -> String {
        var tmp = data
        let base = DK.fromDate(date)
        tmp.config = ShiftConfig(enabled: true, anchorDay: base, anchorOffset: offsetValue, pattern: pattern)
        var parts: [String] = []
        for i in 0..<14 {
            let d = DK.add(base, days: i)
            var name = "-"
            if let id = tmp.cycleTypeID(on: d), let t = tmp.shiftType(id: id) { name = t.name }
            parts.append("\(DK.month(d))/\(DK.day(d)) \(name)")
        }
        return parts.joined(separator: "  ·  ")
    }

    private func save() {
        var cfg = store.data.config
        cfg.pattern = pattern
        cfg.anchorDay = DK.fromDate(date)
        cfg.anchorOffset = offsetValue
        cfg.enabled = true
        store.data.config = cfg
        dismiss()
    }
}

// MARK: 근무 종류 편집

struct ShiftTypesEditor: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        List {
            Section {
                ForEach($store.data.shiftTypes) { $t in
                    NavigationLink {
                        ShiftTypeEditView(t: $t)
                    } label: {
                        HStack(spacing: 10) {
                            ShiftTag(type: t, size: 13)
                            if t.isWork, let r = t.timeRange {
                                Text(verbatim: Fmt.timeText(r.start) + "–" + Fmt.timeText(r.end))
                                    .font(.system(size: 12, design: .rounded))
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .deleteDisabled(!canDelete(t))
                }
                .onDelete(perform: delete)
            } footer: {
                Text("눌러서 이름·색·근무 시간을 바꿀 수 있어요. DAY·GY·SW·OFF·대휴는 삭제할 수 없어요. 필요한 근무는 오른쪽 위 + 로 추가하세요. 근무 시간은 야간 근무 통계에 쓰여요.")
            }
        }
        .navigationTitle("근무 종류")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    let color = Theme.palette[store.data.shiftTypes.count % Theme.palette.count]
                    store.data.shiftTypes.append(
                        ShiftType(id: UUID().uuidString, name: "새 근무", colorHex: color, kind: .custom)
                    )
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
    }

    private func canDelete(_ t: ShiftType) -> Bool {
        let removable: [ShiftKind] = [.custom, .annual, .half]
        let used = store.data.config.pattern.contains { $0.typeID == t.id }
        return removable.contains(t.kind) && !used
    }

    private func delete(_ offsets: IndexSet) {
        let ids = offsets
            .map { store.data.shiftTypes[$0] }
            .filter { canDelete($0) }
            .map { $0.id }
        store.data.shiftTypes.removeAll { ids.contains($0.id) }
    }
}

// MARK: 근무 종류 하나 편집 (이름, 색, 근무 시간)

struct ShiftTypeEditView: View {
    @Binding var t: ShiftType

    private var hasTimeBinding: Binding<Bool> {
        Binding<Bool>(
            get: { t.startMinutes != nil },
            set: { on in
                if on {
                    t.startMinutes = t.startMinutes ?? 9 * 60
                    t.endMinutes = t.endMinutes ?? 18 * 60
                } else {
                    t.startMinutes = nil
                    t.endMinutes = nil
                }
            }
        )
    }

    private var summaryText: String {
        guard t.timeRange != nil else {
            return "근무 시간을 설정하면 야간(밤 10시~새벽 6시) 근무 시간이 통계에 계산돼요."
        }
        var text = "근무 \(Fmt.duration(t.workMinutes)) · 야간 \(Fmt.duration(t.nightMinutes))"
        if t.startMinutes == nil {
            text += "\n(시간을 정하지 않아 22:00~06:00 로 계산 중이에요)"
        }
        return text
    }

    var body: some View {
        Form {
            Section("이름과 색") {
                HStack(spacing: 12) {
                    ColorPicker("", selection: hexBinding($t.colorHex), supportsOpacity: false)
                        .labelsHidden()
                    TextField("이름", text: $t.name)
                }
            }

            if t.isWork {
                Section {
                    Toggle("근무 시간 설정", isOn: hasTimeBinding)
                    if t.startMinutes != nil {
                        DatePicker("시작", selection: timeBinding($t.startMinutes, fallback: 9 * 60), displayedComponents: .hourAndMinute)
                        DatePicker("종료", selection: timeBinding($t.endMinutes, fallback: 18 * 60), displayedComponents: .hourAndMinute)
                    }
                } header: {
                    Text("근무 시간")
                } footer: {
                    Text(summaryText)
                }
            }
        }
        .navigationTitle(t.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: 일정 분류 편집

struct CategoriesEditor: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        List {
            Section {
                ForEach($store.data.categories) { $c in
                    HStack(spacing: 12) {
                        ColorPicker("", selection: hexBinding($c.colorHex), supportsOpacity: false)
                            .labelsHidden()
                        TextField("이름", text: $c.name)
                    }
                    .deleteDisabled(store.data.categories.count <= 1)
                }
                .onDelete { offsets in
                    guard store.data.categories.count - offsets.count >= 1 else { return }
                    store.data.categories.remove(atOffsets: offsets)
                }
            } footer: {
                Text("색 동그라미를 눌러 원하는 색으로 바꿀 수 있어요. 왼쪽으로 밀면 삭제돼요.")
            }
        }
        .navigationTitle("일정 분류")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    let color = Theme.palette[store.data.categories.count % Theme.palette.count]
                    store.data.categories.append(
                        EventCategory(id: UUID().uuidString, name: "새 분류", colorHex: color)
                    )
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
    }
}

// MARK: 공휴일 직접 추가

struct CustomHolidaysView: View {
    @EnvironmentObject var store: AppStore
    @State private var newDate = Date()

    var body: some View {
        List {
            Section {
                DatePicker("날짜", selection: $newDate, displayedComponents: .date)
                Button("빨간 날로 추가") {
                    let k = DK.fromDate(newDate)
                    if !store.data.customHolidays.contains(k) {
                        store.data.customHolidays.append(k)
                        store.data.customHolidays.sort()
                    }
                }
            } footer: {
                Text("기본 제공 공휴일은 \(KoreanHolidays.supportedYears)년이에요. 그 밖의 날짜나 임시공휴일은 여기서 추가하세요. 추가한 날은 대휴 계산의 '휴일'에도 포함돼요.")
            }

            Section("추가한 공휴일") {
                if store.data.customHolidays.isEmpty {
                    Text("없음").foregroundColor(.secondary)
                }
                ForEach(store.data.customHolidays, id: \.self) { k in
                    Text(verbatim: "\(DK.year(k))년 " + Fmt.dayTitle(k))
                }
                .onDelete { offsets in
                    store.data.customHolidays.remove(atOffsets: offsets)
                }
            }
        }
        .navigationTitle("공휴일 직접 추가")
        .navigationBarTitleDisplayMode(.inline)
    }
}
