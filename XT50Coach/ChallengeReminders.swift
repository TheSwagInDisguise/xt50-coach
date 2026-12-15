import Foundation
import UserNotifications

/// The Japan trip: first and last day, both included. Stored as "tripStart" / "tripEnd" (seconds since 1970).
struct Trip: Equatable {
    var start: Date
    var end: Date

    /// The owner's dates, 14 to 28 January 2027, until changed in the app.
    static let defaultStart = Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 14))!
    static let defaultEnd = Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 28))!

    init(start: Date, end: Date) {
        self.start = start
        self.end = max(end, start)
    }

    init(stored start: Double, _ end: Double) {
        self.init(start: start > 0 ? Date(timeIntervalSince1970: start) : Self.defaultStart,
                  end: end > 0 ? Date(timeIntervalSince1970: end) : Self.defaultEnd)
    }

    static func load(_ defaults: UserDefaults = .standard) -> Trip {
        Trip(stored: defaults.double(forKey: "tripStart"), defaults.double(forKey: "tripEnd"))
    }

    private static func days(_ from: Date, _ to: Date, _ calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: from), to: calendar.startOfDay(for: to)).day ?? 0
    }

    func length(calendar: Calendar = .current) -> Int { Self.days(start, end, calendar) + 1 }

    /// Days from today until the first day in Japan; 0 or less once there.
    func daysUntil(from today: Date = .now, calendar: Calendar = .current) -> Int { Self.days(today, start, calendar) }

    /// 1 on the first day in Japan; nil before or after the trip.
    func day(on date: Date = .now, calendar: Calendar = .current) -> Int? {
        let d = Self.days(start, date, calendar) + 1
        return (1...length(calendar: calendar)).contains(d) ? d : nil
    }

    func isOver(on date: Date = .now, calendar: Calendar = .current) -> Bool { Self.days(end, date, calendar) > 0 }

    /// The challenge for a day in Japan; nil past the fifteenth day of a longer trip.
    static func challenge(forDay day: Int) -> Challenge? {
        (1...Challenge.japan.count).contains(day) ? Challenge.japan[day - 1] : nil
    }

    var dates: String {
        "\(start.formatted(.dateTime.day().month())) – \(end.formatted(.dateTime.day().month()))"
    }
}

/// One local notification a day, at a time the user picks, naming that day's challenge: the next prep challenge
/// not yet done before the trip, the day's own challenge in Japan. Nothing after the trip.
enum ChallengeReminders {
    struct Item: Equatable {
        let id: String
        /// Local date and time with no time zone, so it fires at the same clock time in Sydney and in Japan.
        let when: DateComponents
        let title: String
        let body: String
    }

    static let onKey = "reminderOn"
    static let minutesKey = "reminderMinutes"
    static let defaultMinutes = 8 * 60 + 30
    /// iOS keeps at most 64 pending notifications per app.
    static let limit = 60

    static func plan(progress: ChallengeProgress, trip: Trip, minutes: Int, now: Date = .now,
                     calendar: Calendar = .current) -> [Item] {
        var queue = Challenge.prep.filter { progress.done[$0.id] == nil }
        var items: [Item] = []
        let today = calendar.startOfDay(for: now)
        for offset in 0..<limit {
            let day = calendar.date(byAdding: .day, value: offset, to: today)!
            guard !trip.isOver(on: day, calendar: calendar) else { break }
            var when = calendar.dateComponents([.year, .month, .day], from: day)
            when.hour = minutes / 60
            when.minute = minutes % 60
            if offset == 0, let fire = calendar.date(from: when), fire <= now { continue }
            let id = String(format: "challenge-%04d-%02d-%02d", when.year!, when.month!, when.day!)

            if let d = trip.day(on: day, calendar: calendar) {
                let title = "Japan day \(d)"
                if let c = Trip.challenge(forDay: d) {
                    let body = progress.done[c.id] == nil ? "\(c.title): \(c.brief)"
                                                          : "\(c.title) is done already. Pick any challenge you like today."
                    items.append(Item(id: id, when: when, title: title, body: body))
                } else {
                    items.append(Item(id: id, when: when, title: title,
                                      body: "Free day: redo any Japan challenge you'd like a better shot of."))
                }
            } else {
                let left = trip.daysUntil(from: day, calendar: calendar)
                let countdown = left == 1 ? "1 day to Japan" : "\(left) days to Japan"
                if !queue.isEmpty {
                    let c = queue.removeFirst()
                    items.append(Item(id: id, when: when, title: "Today's challenge: \(c.title)",
                                      body: "\(countdown). \(c.brief)"))
                } else {
                    items.append(Item(id: id, when: when, title: countdown,
                                      body: "Every prep challenge is done. Redo one you found hard, or shoot anything in M."))
                }
            }
        }
        return items
    }

    /// Asks iOS for permission to show notifications; calls back on the main queue.
    static func requestPermission(_ done: @escaping (Bool) -> Void) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            DispatchQueue.main.async { done(granted) }
        }
    }

    /// Replaces the pending reminders with a fresh plan from what's stored. Called whenever progress, the trip
    /// dates or the reminder settings change, and when the app comes to the front.
    static func refresh(_ defaults: UserDefaults = .standard) {
        guard !CameraManager.isDemo else { return }
        let on = defaults.bool(forKey: onKey)
        let minutes = defaults.object(forKey: minutesKey) as? Int ?? defaultMinutes
        let items = on ? plan(progress: ChallengeProgress(defaults.string(forKey: "challengeProgress") ?? ""),
                              trip: .load(defaults), minutes: minutes) : []
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            center.removePendingNotificationRequests(withIdentifiers:
                pending.map(\.identifier).filter { $0.hasPrefix("challenge-") })
            for item in items {
                let content = UNMutableNotificationContent()
                content.title = item.title
                content.body = item.body
                content.sound = .default
                let trigger = UNCalendarNotificationTrigger(dateMatching: item.when, repeats: false)
                center.add(UNNotificationRequest(identifier: item.id, content: content, trigger: trigger))
            }
        }
    }
}
