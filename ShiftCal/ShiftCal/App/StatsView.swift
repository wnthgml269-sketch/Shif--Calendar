import SwiftUI

struct StatCard<Content: View>: View {
    let title: String
    let content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundColor(.secondary)
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// 월간 통계(야간 근무 등)와 연차를 보여주는 화면
struct StatsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var mode: Int = 0
    @State private var year: Int
    @State private var month: Int
    @State private var shareItem: ShareFile? = nil

    init(year: Int, month: Int) {
        _year = State(initialValue: year)
        _month = State(initialValue: month)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("보기", selection: $mode) {
                    Text("월간 통계").tag(0)
                    Text("연차").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)

                ScrollView {
                    VStack(spacing: 12) {
                        if mode == 0 {
                            monthSection
                        } else {
                            leaveSection
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("통계")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $shareItem) { item in
                ActivityView(url: item.url)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("완료") { dismiss() }.fontWeight(.semibold)
                }
            }
        }
    }

    // MARK: 월간

    @ViewBuilder
    private var monthSection: some View {
        let data = store.data
        let s = data.monthStats(year: year, month: month)

        navBar(title: "\(year)년 \(month)월", prev: { moveMonth(-1) }, next: { moveMonth(1) })

        StatCard(title: "야간 근무 (밤 10시 ~ 새벽 6시)") {
            HStack(alignment: .top, spacing: 28) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("야간 일수")
                        .font(.system(size: 12, design: .rounded))
                        .foregroundColor(.secondary)
                    bigNumber("\(s.nightDays.count)", "일", warn: false)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("야간 근무 시간")
                        .font(.system(size: 12, design: .rounded))
                        .foregroundColor(.secondary)
                    Text(s.nightMinutes > 0 ? Fmt.duration(s.nightMinutes) : "0시간")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                }
                Spacer(minLength: 0)
            }
            if data.hourlyWage > 0 && s.nightMinutes > 0 {
                let pay = Double(s.nightMinutes) / 60.0 * data.hourlyWage * data.nightPremiumPercent / 100.0
                Divider()
                HStack {
                    Text("예상 야간 가산수당")
                        .font(.system(size: 14, design: .rounded))
                    Spacer()
                    Text(verbatim: Self.won(pay))
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                }
                Text("야간 시간 × 시급 × 가산율(\(Fmt.count(data.nightPremiumPercent))%) 로 계산한 참고용 금액이에요.")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundColor(.secondary)
            }
        }

        StatCard(title: "이번 달 근무 요약") {
            if s.counts.isEmpty {
                Text("표시할 근무가 없어요. 설정에서 교대 주기를 입력해 주세요.")
                    .font(.system(size: 13, design: .rounded))
                    .foregroundColor(.secondary)
            } else {
                HStack {
                    Text("근무한 날")
                        .font(.system(size: 14, design: .rounded))
                    Spacer()
                    Text(verbatim: "\(s.workDays)일")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                }
                if s.workMinutes > 0 {
                    HStack {
                        Text("근무 시간 합계")
                            .font(.system(size: 14, design: .rounded))
                        Spacer()
                        Text(Fmt.duration(s.workMinutes))
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                    }
                }
                Divider()
                ForEach(s.counts) { item in
                    HStack {
                        ShiftTag(type: item.type, size: 13)
                        Spacer()
                        Text(verbatim: "\(item.days)일")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                    }
                }
            }
        }

        StatCard(title: "야간 근무한 날") {
            if s.nightDays.isEmpty {
                Text("이 달에는 야간 근무가 없어요")
                    .font(.system(size: 13, design: .rounded))
                    .foregroundColor(.secondary)
            } else {
                ForEach(s.nightDays) { nd in
                    HStack {
                        Text(dayLabel(nd.day))
                            .font(.system(size: 14, design: .rounded))
                        ShiftTag(type: nd.type, size: 12)
                        Spacer()
                        Text(Fmt.duration(nd.minutes))
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                    }
                }
            }
        }

        Button {
            shareMonthImage()
        } label: {
            Label("이 달 근무표 이미지로 공유", systemImage: "square.and.arrow.up")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .foregroundColor(.primary)

        Text("근무 시간은 설정 → 근무 종류에서 시작·종료 시간을 바꿀 수 있어요. 휴게시간은 빼지 않고, 야간 근무는 근무를 시작한 날 기준으로 집계돼요.")
            .font(.system(size: 12, design: .rounded))
            .foregroundColor(.secondary)
            .padding(.horizontal, 6)
    }

    // MARK: 연차

    private var totalBinding: Binding<Double> {
        Binding<Double>(
            get: { store.data.leaveTotal(year: year) },
            set: { store.data.leaveTotals[String(year)] = $0 }
        )
    }

    @ViewBuilder
    private var leaveSection: some View {
        let data = store.data
        let total = data.leaveTotal(year: year)
        let used = data.leaveUsed(year: year)
        let remaining = total - used
        let entries = data.leaveEntries(year: year)

        navBar(title: "\(year)년", prev: { year -= 1 }, next: { year += 1 })

        StatCard(title: "연차 총 개수") {
            Stepper(value: totalBinding, in: 0...60, step: 0.5) {
                Text(verbatim: "\(Fmt.count(total))개")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
            }
            Text("올해 받은 연차 개수를 입력해 두세요. 연차는 1개, 반차는 0.5개씩 자동으로 차감돼요.")
                .font(.system(size: 12, design: .rounded))
                .foregroundColor(.secondary)
        }

        StatCard(title: "남은 연차") {
            HStack(alignment: .lastTextBaseline) {
                bigNumber(Fmt.count(remaining), "개", warn: remaining < 0)
                Spacer()
                Text(verbatim: "사용 \(Fmt.count(used))개")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundColor(.secondary)
            }
        }

        StatCard(title: "사용 내역") {
            if entries.isEmpty {
                Text("아직 쓴 연차가 없어요. 달력에서 날짜를 눌러 근무를 연차/반차로 바꾸면 여기에 쌓여요.")
                    .font(.system(size: 13, design: .rounded))
                    .foregroundColor(.secondary)
            } else {
                ForEach(entries) { en in
                    HStack {
                        Text(dayLabel(en.day))
                            .font(.system(size: 14, design: .rounded))
                        ShiftTag(type: en.type, size: 12)
                        Spacer()
                        Text(verbatim: "−\(Fmt.count(en.amount))")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                    }
                }
            }
        }
    }

    // MARK: 조각들

    private func navBar(title: String, prev: @escaping () -> Void, next: @escaping () -> Void) -> some View {
        HStack {
            Button(action: prev) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 36, height: 36)
            }
            Spacer()
            Text(title)
                .font(.system(size: 18, weight: .bold, design: .rounded))
            Spacer()
            Button(action: next) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 36, height: 36)
            }
        }
        .foregroundColor(.primary)
    }

    private func bigNumber(_ value: String, _ unit: String, warn: Bool) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 3) {
            Text(value)
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .foregroundColor(warn ? Theme.red : Color.primary)
            Text(unit)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundColor(.secondary)
        }
    }

    private func dayLabel(_ k: Int) -> String {
        "\(DK.month(k))/\(DK.day(k)) (\(DK.weekdayNames[DK.weekday(k)]))"
    }

    static func won(_ v: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        return (f.string(from: NSNumber(value: v.rounded())) ?? "0") + "원"
    }

    private func shareMonthImage() {
        let card = MonthShareCard(data: store.data, year: year, month: month)
            .frame(width: 390)
            .environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        guard let image = renderer.uiImage, let png = image.pngData() else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ShiftLog \(year)-\(month).png")
        try? png.write(to: url)
        shareItem = ShareFile(url: url)
    }

    private func moveMonth(_ delta: Int) {
        let r = DK.addMonths(year: year, month: month, delta: delta)
        year = r.0
        month = r.1
    }
}

struct ShareFile: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

struct ActivityView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

/// 공유용 한 달 근무표 (흰 배경, 근무만 크게)
struct MonthShareCard: View {
    let data: AppData
    let year: Int
    let month: Int

    var body: some View {
        let weekStart = data.weekStartsMonday ? 1 : 0
        let first = DK.make(year, month, 1)
        let lead = (DK.weekday(first) - weekStart + 7) % 7
        let rows = (lead + DK.daysInMonth(year, month) + 6) / 7
        let start = DK.add(first, days: -lead)

        VStack(spacing: 8) {
            Text(verbatim: "\(year)년 \(month)월 근무표")
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundColor(.black)
                .padding(.bottom, 4)
            HStack(spacing: 4) {
                ForEach(0..<7, id: \.self) { i in
                    let w = (weekStart + i) % 7
                    Text(DK.weekdayNames[w])
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundColor(w == 0 ? Theme.red : Color.gray)
                        .frame(maxWidth: .infinity)
                }
            }
            ForEach(0..<rows, id: \.self) { r in
                HStack(spacing: 4) {
                    ForEach(0..<7, id: \.self) { c in
                        let d = DK.add(start, days: r * 7 + c)
                        let inMonth = DK.month(d) == month
                        VStack(spacing: 3) {
                            Text(verbatim: "\(DK.day(d))")
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundColor(data.isRedDay(d) ? Theme.red : Color.black)
                            if inMonth, let t = data.effectiveShift(on: d) {
                                ShiftTag(type: t, size: 11)
                            } else {
                                Color.clear.frame(height: 17)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .opacity(inMonth ? 1 : 0.2)
                    }
                }
            }
            Text("Shift Log")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundColor(.gray)
                .padding(.top, 6)
        }
        .padding(18)
        .background(Color.white)
    }
}
