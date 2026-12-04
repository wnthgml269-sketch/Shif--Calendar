import Foundation

/// 근무 종류의 "성격". 대휴 계산 등에 쓰입니다.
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
}

struct CalEvent: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var day: Int            // yyyyMMdd
    var categoryID: String
    var minutes: Int?       // 시작 시간(0~1439). nil 이면 종일
    var memo: String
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

    init(categories: [EventCategory],
         events: [CalEvent],
         shiftTypes: [ShiftType],
         config: ShiftConfig,
         overrides: [String: String],
         customHolidays: [Int],
         weekStartsMonday: Bool) {
        self.categories = categories
        self.events = events
        self.shiftTypes = shiftTypes
        self.config = config
        self.overrides = overrides
        self.customHolidays = customHolidays
        self.weekStartsMonday = weekStartsMonday
    }

    enum CodingKeys: String, CodingKey {
        case categories, events, shiftTypes, config, overrides, customHolidays, weekStartsMonday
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
            ShiftType(id: "sh_gy", name: "GY", colorHex: "#5766E8", kind: .gy),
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
                       weekStartsMonday: false)
    }
}
