import Foundation

/// 날짜를 yyyyMMdd 정수(예: 20261204)로 다루는 도우미.
/// 시간대/서머타임 영향을 받지 않도록 "달력상의 하루"만 계산합니다.
enum DK {
    static let weekdayNames = ["일", "월", "화", "수", "목", "금", "토"]

    static func make(_ y: Int, _ m: Int, _ d: Int) -> Int { y * 10000 + m * 100 + d }
    static func year(_ k: Int) -> Int { k / 10000 }
    static func month(_ k: Int) -> Int { (k / 100) % 100 }
    static func day(_ k: Int) -> Int { k % 100 }

    /// 1970-01-01 을 0으로 하는 일 번호
    static func ordinal(_ k: Int) -> Int {
        var y = year(k)
        let m = month(k)
        let d = day(k)
        if m <= 2 { y -= 1 }
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let mp = m > 2 ? m - 3 : m + 9
        let doy = (153 * mp + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146097 + doe - 719468
    }

    static func fromOrdinal(_ n: Int) -> Int {
        let z = n + 719468
        let era = (z >= 0 ? z : z - 146096) / 146097
        let doe = z - era * 146097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
        let y = yoe + era * 400
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        return make(m <= 2 ? y + 1 : y, m, d)
    }

    static func add(_ k: Int, days: Int) -> Int { fromOrdinal(ordinal(k) + days) }

    /// 0 = 일요일 ... 6 = 토요일
    static func weekday(_ k: Int) -> Int {
        let n = ordinal(k)
        return ((n % 7) + 7 + 4) % 7
    }

    static func isLeap(_ y: Int) -> Bool { (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 }

    static func daysInMonth(_ y: Int, _ m: Int) -> Int {
        switch m {
        case 2: return isLeap(y) ? 29 : 28
        case 4, 6, 9, 11: return 30
        default: return 31
        }
    }

    static func addMonths(year: Int, month: Int, delta: Int) -> (Int, Int) {
        let total = year * 12 + (month - 1) + delta
        return (total / 12, total % 12 + 1)
    }

    static func today() -> Int { fromDate(Date()) }

    static func fromDate(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return make(c.year ?? 2026, c.month ?? 1, c.day ?? 1)
    }

    static func toDate(_ k: Int) -> Date {
        var c = DateComponents()
        c.year = year(k)
        c.month = month(k)
        c.day = day(k)
        c.hour = 12
        return Calendar.current.date(from: c) ?? Date()
    }
}

enum Fmt {
    static func minutes(from date: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    static func date(fromMinutes m: Int) -> Date {
        Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date()
    }

    static func timeText(_ m: Int) -> String {
        String(format: "%02d:%02d", m / 60, m % 60)
    }

    static func dayTitle(_ k: Int) -> String {
        "\(DK.month(k))월 \(DK.day(k))일 \(DK.weekdayNames[DK.weekday(k)])요일"
    }

    /// 연차 개수 표시: 7 → "7", 7.5 → "7.5"
    static func count(_ d: Double) -> String {
        String(format: "%g", d)
    }

    /// 분 → "8시간", "7시간 30분", "30분"
    static func duration(_ minutes: Int) -> String {
        let h = minutes / 60
        let m = minutes % 60
        if h > 0 && m > 0 { return "\(h)시간 \(m)분" }
        if h > 0 { return "\(h)시간" }
        return "\(m)분"
    }
}
