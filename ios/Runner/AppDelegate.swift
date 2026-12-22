import Flutter
import UIKit
import UserNotifications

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
