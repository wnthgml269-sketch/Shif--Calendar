import Foundation

/// 앱과 위젯이 같은 파일을 보도록 "App Group" 공용 폴더에 저장합니다.
enum AppGroup {
    static let defaultID = "group.com.myshiftcal.app"

    /// AltStore/SideStore 로 설치하면 그룹 이름이 자동으로 바뀌므로,
    /// 바뀐 이름이 Info.plist(ALTAppGroups)에 있으면 그것을 우선 사용합니다.
    static var id: String {
        if let list = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String],
           let first = list.first {
            return first
        }
        return defaultID
    }
}

enum Persistence {
    static var fileURL: URL {
        if let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id) {
            return container.appendingPathComponent("shiftcal.json")
        }
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("shiftcal.json")
    }

    static func load() -> AppData? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(AppData.self, from: data)
    }

    static func save(_ appData: AppData) {
        let encoder = JSONEncoder()
        if let data = try? encoder.encode(appData) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
