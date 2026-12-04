import Foundation
import UserNotifications

/// 일정 알림과 "내일 근무" 알림을 예약합니다.
/// 아이폰은 예약 알림을 최대 64개까지만 허용해서, 가까운 것부터 예약합니다.
enum Notifier {
    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private struct Planned {
        let fire: Date
        let title: String
        let body: String
        let id: String
    }

    static func reschedule(_ data: AppData) {
        let center = UNUserNotificationCenter.current()
        let planned = plan(data)
        center.removeAllPendingNotificationRequests()
        for p in planned.prefix(60) {
            let content = UNMutableNotificationContent()
            content.title = p.title
            content.body = p.body
            content.sound = .default
            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: p.fire)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            center.add(UNNotificationRequest(identifier: p.id, content: content, trigger: trigger))
        }
    }

    private static func plan(_ data: AppData) -> [Planned] {
        let now = Date()
        let cal = Calendar.current
        let today = DK.today()
        var list = [Planned]()

        // 1) 일정 알림 (앞으로 60일 이내)
        for ev in data.events {
            guard let remind = ev.remindMinutes else { continue }
            var cursor = today
            var guardCount = 0
            while guardCount < 80, let s = ev.nextStart(from: cursor, limit: 60) {
                guardCount += 1
                cursor = DK.add(s, days: 1)
                let base: Date
                if let sm = ev.startMinutes {
                    let start = cal.startOfDay(for: DK.toDate(s)).addingTimeInterval(Double(sm) * 60)
                    let fire = start.addingTimeInterval(-Double(remind) * 60)
                    if fire > now {
                        list.append(Planned(fire: fire, title: ev.title,
                                            body: remind == 0 ? "지금 시작해요" : bodyText(remind, Fmt.timeText(sm)),
                                            id: "ev-\(ev.id)-\(s)"))
                    }
                } else {
                    let day = cal.startOfDay(for: DK.toDate(s)).addingTimeInterval(9 * 3600)
                    let fire = day.addingTimeInterval(-Double(remind) * 60)
                    if fire > now {
                        list.append(Planned(fire: fire, title: ev.title,
                                            body: remind >= 1440 ? "내일 일정이에요" : "오늘 일정이에요",
                                            id: "ev-\(ev.id)-\(s)"))
                    }
                }
                if ev.repeatRule == nil { break }
            }
        }

        // 2) 내일 근무 알림 (매일 저녁 8시, 앞으로 14일)
        if data.shiftReminder {
            for i in 0..<14 {
                let day = DK.add(today, days: i)
                let tomorrow = DK.add(day, days: 1)
                guard let t = data.effectiveShift(on: tomorrow) else { continue }
                let fire = cal.startOfDay(for: DK.toDate(day)).addingTimeInterval(20 * 3600)
                if fire > now {
                    var body = "내일은 \(t.name) 근무예요"
                    if t.isWork, let r = t.timeRange {
                        body += " (\(Fmt.timeText(r.start))–\(Fmt.timeText(r.end)))"
                    }
                    list.append(Planned(fire: fire, title: "Shift Log", body: body, id: "shift-\(tomorrow)"))
                }
            }
        }
        return list.sorted { $0.fire < $1.fire }
    }

    private static func bodyText(_ remind: Int, _ time: String) -> String {
        if remind >= 1440 { return "내일 \(time)에 시작해요" }
        if remind >= 60 { return "\(remind / 60)시간 뒤 \(time)에 시작해요" }
        return "\(remind)분 뒤 \(time)에 시작해요"
    }
}
