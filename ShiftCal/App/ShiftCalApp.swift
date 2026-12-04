import SwiftUI
import WidgetKit

final class AppStore: ObservableObject {
    @Published var data: AppData {
        didSet {
            Persistence.save(data)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    init() {
        data = Persistence.load() ?? AppData.makeDefault()
    }

    // MARK: 일정

    func upsert(_ event: CalEvent) {
        if let i = data.events.firstIndex(where: { $0.id == event.id }) {
            data.events[i] = event
        } else {
            data.events.append(event)
        }
    }

    func deleteEvent(id: String) {
        data.events.removeAll { $0.id == id }
    }

    func newEvent(on day: Int) -> CalEvent {
        let cat = data.categories.first?.id ?? ""
        return CalEvent(id: UUID().uuidString, title: "", day: day, categoryID: cat, minutes: nil, memo: "")
    }

    // MARK: 근무

    func setOverride(day: Int, typeID: String?) {
        if let t = typeID {
            data.overrides[String(day)] = t
        } else {
            data.overrides.removeValue(forKey: String(day))
        }
    }
}

@main
struct ShiftCalApp: App {
    @StateObject private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            MonthScreen()
                .environmentObject(store)
        }
    }
}
