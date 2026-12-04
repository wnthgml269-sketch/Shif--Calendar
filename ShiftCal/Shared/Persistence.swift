import Foundation
import Security

/// 앱과 위젯이 같은 파일을 보도록 "App Group" 공용 폴더에 저장합니다.
enum AppGroup {
    static let defaultID = "group.com.myshiftcal.app"

    /// 사이드로딩 도구는 그룹 이름을 바꾸기도 해서, 가능한 이름을 모두 모아 실제로 열리는 첫 번째를 씁니다.
    static var candidates: [String] {
        var list = [String]()
        if let alt = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] {
            list.append(contentsOf: alt)
        }
        list.append(contentsOf: profileGroups())
        list.append(defaultID)
        var seen = Set<String>()
        return list.filter { seen.insert($0).inserted }
    }

    /// 설치된 앱 안의 프로비저닝 파일에서 허용된 그룹 이름을 읽습니다.
    private static func profileGroups() -> [String] {
        var urls = [Bundle.main.bundleURL.appendingPathComponent("embedded.mobileprovision")]
        // 위젯은 앱 안의 PlugIns 에 있으므로 바깥 앱의 파일도 확인합니다.
        let outer = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
        urls.append(outer.appendingPathComponent("embedded.mobileprovision"))
        for url in urls {
            guard let data = try? Data(contentsOf: url),
                  let start = data.range(of: Data("<?xml".utf8)),
                  let end = data.range(of: Data("</plist>".utf8)) else { continue }
            let xml = data.subdata(in: start.lowerBound..<end.upperBound)
            guard let plist = try? PropertyListSerialization.propertyList(from: xml, options: [], format: nil) as? [String: Any],
                  let ent = plist["Entitlements"] as? [String: Any],
                  let groups = ent["com.apple.security.application-groups"] as? [String] else { continue }
            return groups
        }
        return []
    }

    static var resolved: (id: String, url: URL)? {
        for id in candidates {
            if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) {
                return (id, url)
            }
        }
        return nil
    }
}

enum Persistence {
    static var fileURL: URL {
        if let r = AppGroup.resolved {
            return r.url.appendingPathComponent("shiftcal.json")
        }
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("shiftcal.json")
    }

    static var sharingStatus: String {
        if let r = AppGroup.resolved {
            return "연결됨 ✓ (\(r.id))\n위젯이 앱의 데이터를 읽을 수 있어요."
        }
        return "연결 안 됨\n이 설치 방식에서는 앱과 위젯이 데이터를 공유하지 못하고 있어요. 앱을 SideStore/iloader 로 다시 설치해 보세요."
    }

    /// 파일이 실제로 있는지 (위젯이 앱 데이터를 찾았는지 확인용)
    static var hasFile: Bool {
        FileManager.default.fileExists(atPath: fileURL.path)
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
