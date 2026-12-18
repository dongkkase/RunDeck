import AppKit
import RunDeckCore
import UserNotifications

@MainActor
final class CompletionAlerts: NSObject, UNUserNotificationCenterDelegate {
    private let center: UNUserNotificationCenter?
    private var pending: [RunRecord] = []
    private var waiting: [UUID: (RunRecord, String)] = [:]
    private var requesting = false
    private var granted: Bool?
    var onOpen: ((UUID) -> Void)?
    var onError: ((String) -> Void)?
    var enabled: Bool {
        get { !UserDefaults.standard.bool(forKey: "muteCompletionAlerts") }
        set { UserDefaults.standard.set(!newValue, forKey: "muteCompletionAlerts") }
    }
    var inputEnabled: Bool {
        get { !UserDefaults.standard.bool(forKey: "muteInputAlerts") }
        set {
            UserDefaults.standard.set(!newValue, forKey: "muteInputAlerts")
            if !newValue { waiting.keys.forEach { removeInputAlert($0) } }
            updateBadge()
        }
    }

    override init() {
        center = Bundle.main.bundleURL.pathExtension == "app" ? .current() : nil
        super.init()
        center?.delegate = self
        center?.getDeliveredNotifications { [weak self] notifications in
            let identifiers = notifications.map(\.request.identifier).filter { $0.hasPrefix("input.") }
            DispatchQueue.main.async {
                guard let self else { return }
                let stale = identifiers.filter { Self.runID(for: $0).map { self.waiting[$0] == nil } ?? true }
                self.center?.removeDeliveredNotifications(withIdentifiers: stale)
            }
        }
    }

    func prepare(explicit: Bool = false) {
        guard enabled || inputEnabled, let center, !requesting else { return }
        requesting = true
        center.requestAuthorization(options: [.alert, .sound, .badge]) { [weak self] allowed, error in
            DispatchQueue.main.async {
                guard let self else { return }
                let newlyAllowed = self.granted != true && allowed
                self.granted = allowed
                self.requesting = false
                if let error { self.onError?(error.localizedDescription) }
                if !allowed && explicit {
                    self.onError?(localized("Allow notifications for RunDeck in System Settings."))
                }
                let queued = self.pending
                self.pending.removeAll()
                if allowed {
                    self.updateBadge()
                    queued.forEach { self.send($0) }
                    if self.inputEnabled && (newlyAllowed || explicit) {
                        for (run, title) in self.waiting.values { self.notifyInput(run, title: title) }
                    }
                }
            }
        }
    }

    func send(_ run: RunRecord) {
        guard center != nil, enabled else { return }
        if requesting { pending.append(run); return }
        guard granted == true else { return }
        let content = UNMutableNotificationContent()
        content.title = "\(run.command.name) · \(run.status.title)"
        content.body = localized("\(run.resultText) · \(run.duration())  —  Click to view the log")
        content.threadIdentifier = run.command.id.uuidString
        if run.status.isFailure { content.sound = .default }
        add(UNNotificationRequest(identifier: run.id.uuidString, content: content, trigger: nil))
    }

    func inputChanged(_ run: RunRecord, request: InputRequest?) {
        if let request {
            let isNew = waiting[run.id] == nil
            waiting[run.id] = (run, request.title)
            if isNew, granted == true, inputEnabled { notifyInput(run, title: request.title) }
        } else {
            waiting.removeValue(forKey: run.id)
            removeInputAlert(run.id)
        }
        updateBadge()
    }

    private func removeInputAlert(_ id: UUID) {
        let identifiers = ["input." + id.uuidString]
        center?.removePendingNotificationRequests(withIdentifiers: identifiers)
        center?.removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    private func updateBadge() {
        guard granted == true else { return }
        center?.setBadgeCount(inputEnabled ? waiting.count : 0)
    }

    static func inputNotification(_ run: RunRecord, title: String) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "\(run.command.name) · \(title)"
        content.body = localized("Click to make a selection or enter a response.")
        content.threadIdentifier = run.command.id.uuidString
        content.sound = .default
        return UNNotificationRequest(identifier: "input." + run.id.uuidString, content: content, trigger: nil)
    }

    private func notifyInput(_ run: RunRecord, title: String) {
        add(Self.inputNotification(run, title: title))
    }

    private func add(_ request: UNNotificationRequest) {
        let identifier = request.identifier
        center?.add(request) { [weak self] error in
            DispatchQueue.main.async {
                guard let self else { return }
                if let error { self.onError?(error.localizedDescription) }
                if identifier.hasPrefix("input."), let id = Self.runID(for: identifier),
                   self.waiting[id] == nil || !self.inputEnabled {
                    self.removeInputAlert(id)
                }
            }
        }
    }

    nonisolated static func runID(for identifier: String) -> UUID? {
        let string = identifier.hasPrefix("input.") ? String(identifier.dropFirst(6)) : identifier
        return UUID(uuidString: string)
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification,
                                            withCompletionHandler finish: @escaping (UNNotificationPresentationOptions) -> Void) {
        finish([.banner, .sound, .badge])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse,
                                            withCompletionHandler finish: @escaping () -> Void) {
        let id = Self.runID(for: response.notification.request.identifier)
        let dismissed = response.actionIdentifier == UNNotificationDismissActionIdentifier
        DispatchQueue.main.async {
            if let id, !dismissed { self.onOpen?(id) }
            finish()
        }
    }
}
