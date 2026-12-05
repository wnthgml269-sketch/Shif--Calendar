import Foundation

/// 근무 종류의 "성격". 대휴/연차/야간 계산 등에 쓰입니다.
enum ShiftKind: String, Codable, CaseIterable {
    case day, gy, sw, off, annual, half, comp, custom
}

struct EventCategory: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var colorHex: String
}

struct ShiftType: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var colorHex: String
    var kind: ShiftKind
    var startMinutes: Int? = nil   // 근무 시작 (0~1439분). 야간 계산에 사용
    var endMinutes: Int? = nil     // 근무 종료. 시작보다 작으면 다음날 종료
}

/// 일정. 여러 날(startDay~endDay)과 시작/종료 시간을 가질 수 있습니다.
struct CalEvent: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var startDay: Int          // yyyyMMdd
    var endDay: Int            // yyyyMMdd (하루짜리면 startDay 와 같음)
    var categoryID: String
    var startMinutes: Int?     // nil 이면 종일
    var endMinutes: Int?
    var memo: String
    var repeatRule: String? = nil   // nil, "daily", "weekly", "monthly", "yearly"
    var repeatUntil: Int? = nil     // 반복 종료일 yyyyMMdd (nil 이면 계속)
    var remindMinutes: Int? = nil   // 알림: 시작 몇 분 전 (nil 이면 알림 없음). 종일 일정은 그날 오전 9시 기준

    init(id: String,
         title: String,
         startDay: Int,
         endDay: Int,
         categoryID: String,
         startMinutes: Int?,
         endMinutes: Int?,
         memo: String,
         repeatRule: String? = nil,
         repeatUntil: Int? = nil,
         remindMinutes: Int? = nil) {
        self.repeatRule = repeatRule
        self.repeatUntil = repeatUntil
        self.remindMinutes = remindMinutes
        self.id = id
        self.title = title
        self.startDay = startDay
        self.endDay = endDay
        self.categoryID = categoryID
        self.startMinutes = startMinutes
        self.endMinutes = endMinutes
        self.memo = memo
    }

    enum CodingKeys: String, CodingKey {
        case id, title, startDay, endDay, categoryID, startMinutes, endMinutes, memo, repeatRule, repeatUntil, remindMinutes
    }

    /// 예전 버전(하루짜리: day, minutes)으로 저장된 일정도 읽을 수 있게 합니다.
    enum LegacyKeys: String, CodingKey {
        case day, minutes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let l = try decoder.container(keyedBy: LegacyKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        title = (try? c.decode(String.self, forKey: .title)) ?? ""

        var s: Int? = nil
        if let v = try? c.decodeIfPresent(Int.self, forKey: .startDay) { s = v }
        if s == nil, let v = try? l.decodeIfPresent(Int.self, forKey: .day) { s = v }
        let start = s ?? DK.today()
        startDay = start

        var e: Int? = nil
        if let v = try? c.decodeIfPresent(Int.self, forKey: .endDay) { e = v }
        endDay = max(start, e ?? start)

        categoryID = (try? c.decode(String.self, forKey: .categoryID)) ?? ""

        var sm: Int? = nil
        if let v = try? c.decodeIfPresent(Int.self, forKey: .startMinutes) { sm = v }
        if sm == nil, let v = try? l.decodeIfPresent(Int.self, forKey: .minutes) { sm = v }
        startMinutes = sm

        var em: Int? = nil
        if let v = try? c.decodeIfPresent(Int.self, forKey: .endMinutes) { em = v }
        endMinutes = em

        memo = (try? c.decode(String.self, forKey: .memo)) ?? ""
        repeatRule = try? c.decodeIfPresent(String.self, forKey: .repeatRule)
        repeatUntil = try? c.decodeIfPresent(Int.self, forKey: .repeatUntil)
        remindMinutes = try? c.decodeIfPresent(Int.self, forKey: .remindMinutes)
    }
}

struct CycleBlock: Codable, Hashable {
    var typeID: String
    var days: Int
}

struct ShiftConfig: Codable, Hashable {
    var enabled: Bool
    var anchorDay: Int      // 기준 날짜 yyyyMMdd
    var anchorOffset: Int   // 기준 날짜가 주기 안에서 몇 번째(0부터)인지
    var pattern: [CycleBlock]
}

struct AppData: Codable {
    var categories: [EventCategory]
    var events: [CalEvent]
    var shiftTypes: [ShiftType]
    var config: ShiftConfig
    var overrides: [String: String]   // "yyyyMMdd" -> shiftType id
    var customHolidays: [Int]
    var weekStartsMonday: Bool
    var leaveTotals: [String: Double] // "2026" -> 그해 연차 총 개수
    var hourlyWage: Double = 0            // 시급 (야간수당 예상 계산용, 0 이면 계산 안 함)
    var nightPremiumPercent: Double = 50  // 야간 가산율 (%)
    var shiftReminder: Bool = false       // 전날 저녁 "내일 근무" 알림

    init(categories: [EventCategory],
         events: [CalEvent],
         shiftTypes: [ShiftType],
         config: ShiftConfig,
         overrides: [String: String],
         customHolidays: [Int],
         weekStartsMonday: Bool,
         leaveTotals: [String: Double]) {
        self.categories = categories
        self.events = events
        self.shiftTypes = shiftTypes
        self.config = config
        self.overrides = overrides
        self.customHolidays = customHolidays
        self.weekStartsMonday = weekStartsMonday
        self.leaveTotals = leaveTotals
    }

    enum CodingKeys: String, CodingKey {
        case categories, events, shiftTypes, config, overrides, customHolidays, weekStartsMonday, leaveTotals, hourlyWage, nightPremiumPercent, shiftReminder
    }

    // 나중에 항목이 추가되어도 예전 저장 파일을 읽을 수 있게 하나씩 안전하게 읽습니다.
    init(from decoder: Decoder) throws {
        let base = AppData.makeDefault()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        categories = (try? c.decode([EventCategory].self, forKey: .categories)) ?? base.categories
        events = (try? c.decode([CalEvent].self, forKey: .events)) ?? []
        shiftTypes = (try? c.decode([ShiftType].self, forKey: .shiftTypes)) ?? base.shiftTypes
        config = (try? c.decode(ShiftConfig.self, forKey: .config)) ?? base.config
        overrides = (try? c.decode([String: String].self, forKey: .overrides)) ?? [:]
        customHolidays = (try? c.decode([Int].self, forKey: .customHolidays)) ?? []
        weekStartsMonday = (try? c.decode(Bool.self, forKey: .weekStartsMonday)) ?? false
        leaveTotals = (try? c.decode([String: Double].self, forKey: .leaveTotals)) ?? [:]
        hourlyWage = (try? c.decode(Double.self, forKey: .hourlyWage)) ?? 0
        nightPremiumPercent = (try? c.decode(Double.self, forKey: .nightPremiumPercent)) ?? 50
        shiftReminder = (try? c.decode(Bool.self, forKey: .shiftReminder)) ?? false
    }

    static func makeDefault() -> AppData {
        let cats = [
            EventCategory(id: "cat_etc", name: "기타", colorHex: "#8E99A8"),
            EventCategory(id: "cat_study", name: "시험/공부", colorHex: "#5B8DEF"),
            EventCategory(id: "cat_meet", name: "약속", colorHex: "#F28B54"),
            EventCategory(id: "cat_work", name: "회사", colorHex: "#3FB68B")
        ]
        let types = [
            ShiftType(id: "sh_day", name: "DAY", colorHex: "#F6C15B", kind: .day),
            ShiftType(id: "sh_gy", name: "GY", colorHex: "#5766E8", kind: .gy, startMinutes: 22 * 60, endMinutes: 6 * 60),
            ShiftType(id: "sh_sw", name: "SW", colorHex: "#38B2A0", kind: .sw),
            ShiftType(id: "sh_off", name: "OFF", colorHex: "#D9DDE3", kind: .off),
            ShiftType(id: "sh_annual", name: "연차", colorHex: "#F2705F", kind: .annual),
            ShiftType(id: "sh_half", name: "반차", colorHex: "#F7A99D", kind: .half),
            ShiftType(id: "sh_comp", name: "대휴", colorHex: "#A78BFA", kind: .comp)
        ]
        // DAY 6 → OFF 2 → GY 6 → OFF 2 → SW 6 → OFF 2  (24일 주기)
        let pattern = [
            CycleBlock(typeID: "sh_day", days: 6),
            CycleBlock(typeID: "sh_off", days: 2),
            CycleBlock(typeID: "sh_gy", days: 6),
            CycleBlock(typeID: "sh_off", days: 2),
            CycleBlock(typeID: "sh_sw", days: 6),
            CycleBlock(typeID: "sh_off", days: 2)
        ]
        let config = ShiftConfig(enabled: false, anchorDay: DK.today(), anchorOffset: 0, pattern: pattern)
        return AppData(categories: cats,
                       events: [],
                       shiftTypes: types,
                       config: config,
                       overrides: [:],
                       customHolidays: [],
                       weekStartsMonday: false,
                       leaveTotals: [:])
    }
}
