import Foundation

struct CompSummary {
    let standardRest: Int   // 기본 근무자 휴일 수 (토·일 + 공휴일, 겹치면 1일)
    let myOff: Int          // 내 교대표상의 OFF 일수
    let earned: Int         // 대휴 발생 개수 = max(0, standardRest - myOff)
    let used: Int           // 이 달에 대휴로 지정한 날 수

    var remaining: Int { earned - used }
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

    func dayEvents(_ day: Int) -> [CalEvent] {
        events
            .filter { $0.day == day }
            .sorted { a, b in
                let am = a.minutes ?? -1
                let bm = b.minutes ?? -1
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
}
