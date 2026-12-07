// Presents EventKitUI's "new event" editor, pre-filled, and reports what the
// user did through the dispatcher.

import EventKit
import EventKitUI
import UIKit

/// Immediate answers of DNCalAddEvent. Same numbers as lib/src/codec.dart.
enum DNCalCode {
    static let pending: Int32 = 0
    static let unavailable: Int32 = 2
    static let busy: Int32 = 3
    static let invalid: Int32 = 4
}

/// The one event type sent to Dart: the editor closed.
private let eventResult: Int32 = 1

/// The JSON Dart sends, decoded. See specs/plugin-api.md.
struct DNCalEventSpec {
    let title: String
    let startMs: Int64
    let endMs: Int64
    let allDay: Bool
    let notes: String?
    let location: String?
    let url: String?
    let recurrence: String
    let recurrenceEndMs: Int64?
    let alertsSec: [Int64]

    init?(json: String) {
        guard let data = json.data(using: .utf8),
              let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let title = o["title"] as? String, !title.isEmpty,
              let start = (o["startMs"] as? NSNumber)?.int64Value,
              let end = (o["endMs"] as? NSNumber)?.int64Value
        else { return nil }
        self.title = title
        self.startMs = start
        self.endMs = end
        self.allDay = (o["allDay"] as? Bool) ?? false
        self.notes = o["notes"] as? String
        self.location = o["location"] as? String
        self.url = o["url"] as? String
        self.recurrence = (o["recurrence"] as? String) ?? "none"
        self.recurrenceEndMs = (o["recurrenceEndMs"] as? NSNumber)?.int64Value
        self.alertsSec = ((o["alertsSec"] as? [NSNumber]) ?? []).map { $0.int64Value }
    }
}

final class DNCalEditor: NSObject, EKEventEditViewDelegate, UIAdaptivePresentationControllerDelegate {
    /// Held for the life of the app: the editor's delegate is weak, and a
    /// delegate that goes away means the result never arrives.
    static let shared = DNCalEditor()

    private let store = EKEventStore()
    private var activeToken: Int64?
    private weak var activeController: EKEventEditViewController?

    // MARK: entry point

    func addEvent(token: Int64, json: String) -> Int32 {
        if activeToken != nil { return DNCalCode.busy }
        guard let spec = DNCalEventSpec(json: json) else {
            dnCalLog("invalid event JSON")
            return DNCalCode.invalid
        }
        if #available(iOS 17.0, *) {
            // iOS 17 runs the editor outside the app: no calendar access needed.
            return present(spec, token: token)
        }
        return addEventBefore17(spec, token: token)
    }

    @available(iOS, deprecated: 17.0)
    private func addEventBefore17(_ spec: DNCalEventSpec, token: Int64) -> Int32 {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .authorized:
            return present(spec, token: token)
        case .notDetermined:
            activeToken = token  // busy while the permission alert is up
            store.requestAccess(to: .event) { [weak self] granted, error in
                DispatchQueue.main.async {
                    guard let self = self, self.activeToken == token else { return }
                    if granted {
                        self.activeToken = nil
                        if self.present(spec, token: token) != DNCalCode.pending {
                            self.finish(token: token, status: "unavailable", eventId: nil)
                        }
                    } else {
                        dnCalLog("calendar access denied \(error.map { "(\($0))" } ?? "")")
                        self.finish(token: token, status: "unavailable", eventId: nil)
                    }
                }
            }
            return DNCalCode.pending
        default:
            dnCalLog("calendar access denied or restricted; add NSCalendarsUsageDescription for iOS 15-16")
            return DNCalCode.unavailable
        }
    }

    // MARK: building and presenting

    private func present(_ spec: DNCalEventSpec, token: Int64) -> Int32 {
        guard let top = DNCalEditor.topViewController() else {
            dnCalLog("no view controller to present from")
            return DNCalCode.unavailable
        }
        let controller = EKEventEditViewController()
        controller.eventStore = store
        controller.event = makeEvent(spec)
        controller.editViewDelegate = self
        activeToken = token
        activeController = controller
        top.present(controller, animated: true)
        // Swipe-down to dismiss counts as cancel.
        controller.presentationController?.delegate = self
        return DNCalCode.pending
    }

    private func makeEvent(_ spec: DNCalEventSpec) -> EKEvent {
        let event = EKEvent(eventStore: store)
        event.title = spec.title
        if spec.allDay {
            // Dart sends the date as written, at UTC midnight: read it back as
            // a plain date and place it at local midnight.
            event.isAllDay = true
            event.timeZone = nil
            event.startDate = DNCalEditor.localMidnight(fromUTCMidnightMs: spec.startMs)
            event.endDate = DNCalEditor.localMidnight(fromUTCMidnightMs: spec.endMs)
        } else {
            event.startDate = Date(timeIntervalSince1970: Double(spec.startMs) / 1000)
            event.endDate = Date(timeIntervalSince1970: Double(spec.endMs) / 1000)
        }
        event.notes = spec.notes
        event.location = spec.location
        if let u = spec.url { event.url = URL(string: u) }
        if let rule = DNCalEditor.recurrenceRule(spec) { event.recurrenceRules = [rule] }
        event.alarms = spec.alertsSec.map { EKAlarm(relativeOffset: -TimeInterval($0)) }
        return event
    }

    static func localMidnight(fromUTCMidnightMs ms: Int64) -> Date {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let d = utc.dateComponents([.year, .month, .day],
                                   from: Date(timeIntervalSince1970: Double(ms) / 1000))
        return Calendar.current.date(from: DateComponents(year: d.year, month: d.month, day: d.day))!
    }

    static func recurrenceRule(_ spec: DNCalEventSpec) -> EKRecurrenceRule? {
        let freq: EKRecurrenceFrequency
        switch spec.recurrence {
        case "daily": freq = .daily
        case "weekly": freq = .weekly
        case "monthly": freq = .monthly
        case "yearly": freq = .yearly
        default: return nil
        }
        var end: EKRecurrenceEnd?
        if let ms = spec.recurrenceEndMs {
            // The last day the event may occur on, through its end.
            let day = localMidnight(fromUTCMidnightMs: ms)
            let lastMoment = Calendar.current.date(byAdding: DateComponents(day: 1, second: -1), to: day)!
            end = EKRecurrenceEnd(end: lastMoment)
        }
        return EKRecurrenceRule(recurrenceWith: freq, interval: 1, end: end)
    }

    static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        let window = scene?.windows.first { $0.isKeyWindow } ?? scene?.windows.first
        var top = window?.rootViewController
        while let next = top?.presentedViewController, !next.isBeingDismissed {
            top = next
        }
        return top
    }

    // MARK: results

    func eventEditViewController(_ controller: EKEventEditViewController,
                                 didCompleteWith action: EKEventEditViewAction) {
        let eventId = action == .saved ? controller.event?.eventIdentifier : nil
        controller.dismiss(animated: true)
        guard let token = activeToken else { return }
        finish(token: token, status: action == .saved ? "saved" : "canceled", eventId: eventId)
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        guard let token = activeToken else { return }
        finish(token: token, status: "canceled", eventId: nil)
    }

    private func finish(token: Int64, status: String, eventId: String?) {
        guard activeToken == token else { return }
        activeToken = nil
        activeController = nil
        var body: [String: Any] = ["status": status]
        if let eventId = eventId { body["eventId"] = eventId }
        let data = (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
        dnCalFireToDart(token: token, type: eventResult,
                        payload: String(data: data, encoding: .utf8) ?? "{}")
    }

    /// Called when Dart starts a new session (hot restart): nobody is waiting
    /// for the open editor any more, so close it and stop being busy.
    func resetForNewSession() {
        activeToken = nil
        if let c = activeController {
            activeController = nil
            c.dismiss(animated: false)
        }
    }
}
