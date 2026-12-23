import Flutter
import UIKit
import UserNotifications
#if canImport(AlarmKit)
import ActivityKit
import AlarmKit
import SwiftUI
#endif

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Show Ribo's reminders even while the app is open.
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "RiboReminders") {
      RiboReminders.register(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "CookingTimers") {
      CookingTimers.register(messenger: registrar.messenger())
    }
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    // With the app in front, the cook screen shows the timer and rings.
    if notification.request.identifier.hasPrefix(CookingTimers.prefix) { return completionHandler([]) }
    super.userNotificationCenter(center, willPresent: notification, withCompletionHandler: completionHandler)
  }
}

/// « Qu'est-ce qu'on mange aujourd'hui ? » and expiry alerts, scheduled on the phone (no server, no package).
enum RiboReminders {
  static let dailyId = "ribo.daily"
  static let expiryPrefix = "ribo.expiry."

  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "ribo/reminders", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      let center = UNUserNotificationCenter.current()
      switch call.method {
      case "requestPermission":
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
          DispatchQueue.main.async { result(granted) }
        }
      case "scheduleDaily":
        guard let args = call.arguments as? [String: Any],
              let hour = args["hour"] as? Int, let minute = args["minute"] as? Int else {
          result(FlutterError(code: "arguments", message: "hour and minute are required", details: nil))
          return
        }
        var time = DateComponents()
        time.hour = hour
        time.minute = minute
        let trigger = UNCalendarNotificationTrigger(dateMatching: time, repeats: true)
        center.add(request(dailyId, args["title"] as? String, args["body"] as? String, trigger)) { error in
          DispatchQueue.main.async { result(error.map { FlutterError(code: "schedule", message: $0.localizedDescription, details: nil) }) }
        }
      case "cancelDaily":
        center.removePendingNotificationRequests(withIdentifiers: [dailyId])
        result(nil)
      case "scheduleExpiry":
        let alerts = call.arguments as? [[String: Any]] ?? []
        center.getPendingNotificationRequests { pending in
          center.removePendingNotificationRequests(
            withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(expiryPrefix) })
          for alert in alerts {
            guard let id = alert["id"] as? Int, let millis = alert["at"] as? Int else { continue }
            let date = Date(timeIntervalSince1970: TimeInterval(millis) / 1000)
            guard date > Date() else { continue }
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            center.add(request("\(expiryPrefix)\(id)", alert["title"] as? String, alert["body"] as? String, trigger))
          }
          DispatchQueue.main.async { result(nil) }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func request(_ id: String, _ title: String?, _ body: String?, _ trigger: UNNotificationTrigger)
    -> UNNotificationRequest
  {
    let content = UNMutableNotificationContent()
    content.title = title ?? "Ribo"
    content.body = body ?? ""
    content.sound = .default
    return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
  }
}

/// Cooking timers that ring with the phone locked: a real alarm from iOS 26, heard even in silent mode, and a
/// notification with sound before that or when alarms are refused.
enum CookingTimers {
  static let prefix = "ribo.timer."

  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "ribo/timers", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "requestPermission":
        Task { @MainActor in result(await requestPermission()) }
      case "sync":
        let args = call.arguments as? [String: Any] ?? [:]
        let timers = (args["timers"] as? [[String: Any]] ?? []).compactMap(Item.init)
        let stop = args["stop"] as? String ?? "Stop"
        Task { @MainActor in result(await sync(timers, stop: stop)) }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private struct Item {
    let id: Int
    let at: Date
    let title: String
    let body: String

    init?(_ map: [String: Any]) {
      guard let id = map["id"] as? Int, let millis = map["at"] as? Int else { return nil }
      self.id = id
      at = Date(timeIntervalSince1970: TimeInterval(millis) / 1000)
      title = map["title"] as? String ?? "Ribo"
      body = map["body"] as? String ?? ""
    }
  }

  @MainActor private static func requestPermission() async -> Bool {
    #if canImport(AlarmKit)
      if #available(iOS 26.0, *) {
        if AlarmManager.shared.authorizationState == .authorized { return true }
        if let state = try? await AlarmManager.shared.requestAuthorization(), state == .authorized { return true }
      }
    #endif
    return (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
  }

  /// Replaces every timer. True when the phone rings by itself, even with the app in front.
  @MainActor private static func sync(_ items: [Item], stop: String) async -> Bool {
    let center = UNUserNotificationCenter.current()
    let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
    center.removePendingNotificationRequests(withIdentifiers: old)
    let shown = await center.deliveredNotifications().map(\.request.identifier).filter { $0.hasPrefix(prefix) }
    center.removeDeliveredNotifications(withIdentifiers: shown)
    #if canImport(AlarmKit)
      if #available(iOS 26.0, *), AlarmManager.shared.authorizationState == .authorized {
        if await syncAlarms(items, stop: stop) { return true }
      }
    #endif
    for item in items where item.at > Date() {
      let content = UNMutableNotificationContent()
      content.title = item.body
      content.body = item.title
      content.sound = .default
      content.interruptionLevel = .timeSensitive
      let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(item.at.timeIntervalSinceNow, 0.5), repeats: false)
      try? await center.add(UNNotificationRequest(identifier: "\(prefix)\(item.id)", content: content, trigger: trigger))
    }
    return false
  }

  #if canImport(AlarmKit)
    @available(iOS 26.0, *)
    private struct Metadata: AlarmMetadata {}

    @available(iOS 26.0, *)
    private static func uuid(_ id: Int) -> UUID {
      UUID(uuidString: "5249424F-0000-4000-8000-" + String(format: "%012X", id & 0xFFFF_FFFF)) ?? UUID()
    }

    @available(iOS 26.0, *)
    @MainActor private static func syncAlarms(_ items: [Item], stop: String) async -> Bool {
      let manager = AlarmManager.shared
      let wanted = Set(items.map { uuid($0.id) })
      let known = (try? manager.alarms) ?? []
      for alarm in known where !wanted.contains(alarm.id) { try? manager.cancel(id: alarm.id) }
      let kept = Set(known.map(\.id))
      for item in items where item.at > Date() && !kept.contains(uuid(item.id)) {
        let alert = AlarmPresentation.Alert(
          title: LocalizedStringResource(stringLiteral: item.body),
          stopButton: AlarmButton(
            text: LocalizedStringResource(stringLiteral: stop), textColor: .white, systemImageName: "stop.fill"))
        // Mango: the system writes the message in this colour on black, where the green can't be read.
        let attributes = AlarmAttributes<Metadata>(
          presentation: AlarmPresentation(alert: alert), tintColor: Color(red: 0xF0 / 255, green: 0xA0 / 255, blue: 0x30 / 255))
        do {
          _ = try await manager.schedule(
            id: uuid(item.id), configuration: .alarm(schedule: .fixed(item.at), attributes: attributes))
        } catch {
          // Refused or too many alarms: leave none behind, or the notification would ring a second time.
          for i in items { try? manager.cancel(id: uuid(i.id)) }
          return false
        }
      }
      return true
    }
  #endif
}
