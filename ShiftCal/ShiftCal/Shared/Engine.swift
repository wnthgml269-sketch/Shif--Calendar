import Foundation

struct CompSummary {
    let standardRest: Int   // 기본 근무자 휴일 수 (토·일 + 공휴일, 겹치면 1일)
    let myOff: Int          // 내 교대표상의 OFF 일수
    let earned: Int         // 대휴 발생 개수 = max(0, standardRest - myOff)
    let used: Int           // 이 달에 대휴로 지정한 날 수

    var remaining: Int { earned - used }
}

struct ShiftCount: Identifiable {
    let type: ShiftType
    let days: Int
    var id: String { type.id }
}

struct NightDay: Identifiable {
    let day: Int
    let type: ShiftType
    let minutes: Int
    var id: Int { day }
}

struct MonthStats {
    var counts: [ShiftCount]
    var workDays: Int
    var workMinutes: Int
    var nightDays: [NightDay]
    var nightMinutes: Int
}

struct LeaveEntry: Identifiable {
    let day: Int
    let type: ShiftType
    let amount: Double
    var id: Int { day }
}

/// 야간(밤 10시 ~ 새벽 6시)과 겹치는 시간 계산
enum NightCalc {
    static func minutes(start: Int, end: Int) -> Int {
        var e = end
        if e <= start { e += 1440 }
        let windows: [(Int, Int)] = [(0, 360), (1320, 1800), (2760, 3240)]
        var total = 0
        for w in windows {
            let lo = max(start, w.0)
            let hi = min(e, w.1)
            if hi > lo { total += hi - lo }
        }
        return total
    }
}

extension ShiftType {
    /// 일하는 근무인지 (휴무/연차/반차/대휴/OFF 는 제외)
    var isWork: Bool {
        kind == .day || kind == .gy || kind == .sw || kind == .custom
    }

    /// 시간이 설정되어 있으면 그 시간, GY 인데 비어 있으면 22:00~06:00 로 계산합니다.
    var timeRange: (start: Int, end: Int)? {
        if let s = startMinutes, let e = endMinutes { return (s, e) }
        if kind == .gy { return (22 * 60, 6 * 60) }
        return nil
    }

    var workMinutes: Int {
        guard isWork, let r = timeRange else { return 0 }
        var e = r.end
        if e <= r.start { e += 1440 }
        return e - r.start
    }

    var nightMinutes: Int {
        guard isWork, let r = timeRange else { return 0 }
        return NightCalc.minutes(start: r.start, end: r.end)
    }
}

extension CalEvent {
    var isMultiDay: Bool { endDay > startDay }
    var isRepeating: Bool { repeatRule != nil }

    /// 반복 일정에서 s 날짜가 "시작되는 날"인지
    private func occurrenceStarts(on s: Int) -> Bool {
        guard let rule = repeatRule, s >= startDay else { return false }
        if let u = repeatUntil, s > u { return false }
        switch rule {
        case "daily": return true
        case "weekly": return (DK.ordinal(s) - DK.ordinal(startDay)) % 7 == 0
        case "monthly": return DK.day(s) == DK.day(startDay)
        case "yearly": return DK.month(s) == DK.month(startDay) && DK.day(s) == DK.day(startDay)
        default: return false
        }
    }

    /// 그날 이 일정이 있는지 (반복 포함)
    func occurs(on day: Int) -> Bool {
        if repeatRule == nil { return startDay <= day && day <= endDay }
        let span = min(60, max(0, DK.ordinal(endDay) - DK.ordinal(startDay)))
        for k in 0...span {
            if occurrenceStarts(on: DK.add(day, days: -k)) { return true }
        }
        return false
    }

    /// 그날이 속한 반복 회차의 시작일 (반복이 아니면 startDay)
    func occurrenceStart(containing day: Int) -> Int {
        if repeatRule == nil { return startDay }
        let span = min(60, max(0, DK.ordinal(endDay) - DK.ordinal(startDay)))
        for k in 0...span {
            let s = DK.add(day, days: -k)
            if occurrenceStarts(on: s) { return s }
        }
        return startDay
    }

    /// 어떤 날 이후(포함) 처음 시작하는 회차의 시작일. 없으면 nil (알림 예약용, 최대 limit 일 앞까지 탐색)
    func nextStart(from day: Int, limit: Int = 90) -> Int? {
        if repeatRule == nil { return startDay >= day ? startDay : nil }
        for k in 0...limit {
            let s = DK.add(day, days: k)
            if occurrenceStarts(on: s) { return s }
        }
        return nil
    }

    var repeatLabel: String? {
        switch repeatRule {
        case "daily": return "매일"
        case "weekly": return "매주"
        case "monthly": return "매월"
        case "yearly": return "매년"
        default: return nil
        }
    }

    /// 그날 칸에 보여줄 시간 문구
    func timeLabel(on day: Int) -> String? {
        if repeatRule != nil {
            let s0 = occurrenceStart(containing: day)
            let span = max(0, DK.ordinal(endDay) - DK.ordinal(startDay))
            let e0 = DK.add(s0, days: span)
            if span == 0 {
                guard let s = startMinutes else { return nil }
                if let e = endMinutes { return Fmt.timeText(s) + "–" + Fmt.timeText(e) }
                return Fmt.timeText(s)
            }
            if day == s0, let s = startMinutes { return Fmt.timeText(s) + " 시작" }
            if day == e0, let e = endMinutes { return Fmt.timeText(e) + " 종료" }
            return nil
        }
        if startDay == endDay {
            guard let s = startMinutes else { return nil }
            if let e = endMinutes { return Fmt.timeText(s) + "–" + Fmt.timeText(e) }
            return Fmt.timeText(s)
        }
        if day == startDay, let s = startMinutes { return Fmt.timeText(s) + " 시작" }
        if day == endDay, let e = endMinutes { return Fmt.timeText(e) + " 종료" }
        return nil
    }

    /// 예: "12/4 ~ 12/6"
    var periodLabel: String? {
        guard isMultiDay else { return nil }
        return "\(DK.month(startDay))/\(DK.day(startDay)) ~ \(DK.month(endDay))/\(DK.day(endDay))"
    }
}

extension AppData {
    // MARK: 조회

    func shiftType(id: String) -> ShiftType? { shiftTypes.first { $0.id == id } }
    func category(id: String) -> EventCategory? { categories.first { $0.id == id } }

    // MARK: 교대 주기

    var cycleLength: Int { config.pattern.reduce(0) { $0 + max(0, $1.days) } }

    /// 그날이 주기(예: 24일) 안에서 몇 번째 칸(0부터)인지
    func cyclePosition(on day: Int) -> Int? {
        let len = cycleLength
        guard len > 0 else { return nil }
        let diff = DK.ordinal(day) - DK.ordinal(config.anchorDay)
        var pos = (diff + config.anchorOffset) % len
        if pos < 0 { pos += len }
        return pos
    }

    /// 교대 주기만으로 계산한 그날의 근무 종류 id
    func cycleTypeID(on day: Int) -> String? {
        guard config.enabled, let pos = cyclePosition(on: day) else { return nil }
        var acc = 0
        for block in config.pattern {
            let d = max(0, block.days)
            if pos < acc + d { return block.typeID }
            acc += d
        }
        return nil
    }

    func overrideTypeID(on day: Int) -> String? { overrides[String(day)] }

    /// 화면에 보여줄 근무 (직접 지정한 것이 있으면 그것, 없으면 교대 주기)
    func effectiveShift(on day: Int) -> ShiftType? {
        if let o = overrides[String(day)], let t = shiftType(id: o) { return t }
        if let c = cycleTypeID(on: day) { return shiftType(id: c) }
        return nil
    }

    // MARK: 일정

    private func sortMinutes(_ e: CalEvent, on day: Int) -> Int {
        day == e.occurrenceStart(containing: day) ? (e.startMinutes ?? -1) : -1
    }

    /// 그날에 걸쳐 있는 일정 (여러 날 일정 먼저, 그다음 시간순)
    func dayEvents(_ day: Int) -> [CalEvent] {
        events
            .filter { $0.occurs(on: day) }
            .sorted { a, b in
                if a.isMultiDay != b.isMultiDay { return a.isMultiDay }
                let am = sortMinutes(a, on: day)
                let bm = sortMinutes(b, on: day)
                if am != bm { return am < bm }
                return a.title < b.title
            }
    }

    // MARK: 공휴일

    func holidayName(_ day: Int) -> String? {
        if let n = KoreanHolidays.names[day] { return n }
        if customHolidays.contains(day) { return "공휴일" }
        return nil
    }

    /// 빨간 날 (일요일 또는 공휴일)
    func isRedDay(_ day: Int) -> Bool {
        holidayName(day) != nil || DK.weekday(day) == 0
    }

    /// 기본 근무자의 휴일 (토·일·공휴일)
    func isStandardRest(_ day: Int) -> Bool {
        let w = DK.weekday(day)
        return w == 0 || w == 6 || holidayName(day) != nil
    }

    // MARK: 대휴

    /// 한 달의 대휴 계산
    ///  대휴 발생 = (그 달의 토·일·공휴일 수) - (내 교대표상 OFF 일수)
    func compSummary(year: Int, month: Int) -> CompSummary {
        let dim = DK.daysInMonth(year, month)
        var rest = 0
        var off = 0
        var used = 0
        for d in 1...dim {
            let k = DK.make(year, month, d)
            if isStandardRest(k) { rest += 1 }
            if let id = cycleTypeID(on: k), let t = shiftType(id: id), t.kind == .off { off += 1 }
            if let o = overrides[String(k)], let t = shiftType(id: o), t.kind == .comp { used += 1 }
        }
        return CompSummary(standardRest: rest, myOff: off, earned: max(0, rest - off), used: used)
    }

    // MARK: 월간 통계 (야간 등)

    /// 근무는 "시작한 날" 기준으로 집계합니다. (예: 12/31 야간은 12월에 포함)
    func monthStats(year: Int, month: Int) -> MonthStats {
        let dim = DK.daysInMonth(year, month)
        var countByType = [String: Int]()
        var workDays = 0
        var workMinutes = 0
        var nights = [NightDay]()
        var nightTotal = 0
        for d in 1...dim {
            let k = DK.make(year, month, d)
            guard let t = effectiveShift(on: k) else { continue }
            countByType[t.id, default: 0] += 1
            if t.isWork {
                workDays += 1
                workMinutes += t.workMinutes
                let nm = t.nightMinutes
                if nm > 0 {
                    nights.append(NightDay(day: k, type: t, minutes: nm))
                    nightTotal += nm
                }
            }
        }
        var counts = [ShiftCount]()
        for t in shiftTypes {
            if let n = countByType[t.id], n > 0 {
                counts.append(ShiftCount(type: t, days: n))
            }
        }
        return MonthStats(counts: counts,
                          workDays: workDays,
                          workMinutes: workMinutes,
                          nightDays: nights,
                          nightMinutes: nightTotal)
    }

    // MARK: 연차

    func leaveTotal(year: Int) -> Double { leaveTotals[String(year)] ?? 0 }

    /// 그 해에 쓴 연차(1개)·반차(0.5개) 목록
    func leaveEntries(year: Int) -> [LeaveEntry] {
        var list = [LeaveEntry]()
        for (key, typeID) in overrides {
            guard let day = Int(key), DK.year(day) == year, let t = shiftType(id: typeID) else { continue }
            if t.kind == .annual {
                list.append(LeaveEntry(day: day, type: t, amount: 1.0))
            } else if t.kind == .half {
                list.append(LeaveEntry(day: day, type: t, amount: 0.5))
            }
        }
        return list.sorted { $0.day < $1.day }
    }

    func leaveUsed(year: Int) -> Double {
        leaveEntries(year: year).reduce(0) { $0 + $1.amount }
    }

    func leaveRemaining(year: Int) -> Double {
        leaveTotal(year: year) - leaveUsed(year: year)
    }
}
