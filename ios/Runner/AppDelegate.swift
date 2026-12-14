import AudioToolbox
import Flutter
import PassKit
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, PKAddPassesViewControllerDelegate {
  private let notificationChannelName = "com.example.loyallig_flutter/notification_permissions"
  private let appleWalletChannelName = "com.azeraholding.loyalty/apple_wallet"
  private var pendingApplePassResult: FlutterResult?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if #available(iOS 10.0, *) {
      UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    if let registrar = engineBridge.pluginRegistry.registrar(
      forPlugin: "NotificationPermissionsChannel"
    ) {
      let channel = FlutterMethodChannel(
        name: notificationChannelName,
        binaryMessenger: registrar.messenger()
      )
      channel.setMethodCallHandler { [weak self] call, result in
        self?.handleNotificationMethod(call: call, result: result)
      }
    }

    if let walletRegistrar = engineBridge.pluginRegistry.registrar(
      forPlugin: "AppleWalletChannel"
    ) {
      let walletChannel = FlutterMethodChannel(
        name: appleWalletChannelName,
        binaryMessenger: walletRegistrar.messenger()
      )
      walletChannel.setMethodCallHandler { [weak self] call, result in
        self?.handleAppleWalletMethod(call: call, result: result)
      }
    }
  }

  private func handleNotificationMethod(
    call: FlutterMethodCall,
    result: @escaping FlutterResult
  ) {
    switch call.method {
    case "checkStatus":
      checkNotificationPermissionStatus(result: result)
    case "requestPermission":
      requestNotificationPermission(result: result)
    case "openNotificationSettings":
      openAppNotificationSettings(result: result)
    case "setBadgeCount":
      let count = (call.arguments as? [String: Any])?["count"] as? Int ?? 0
      setAppBadgeCount(count, result: result)
    case "playNotificationSound":
      playDefaultNotificationSound(result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func playDefaultNotificationSound(result: @escaping FlutterResult) {
    DispatchQueue.main.async {
      AudioServicesPlaySystemSound(1007)
      result(true)
    }
  }

  private func setAppBadgeCount(_ count: Int, result: @escaping FlutterResult) {
    let safeCount = count < 0 ? 0 : count
    DispatchQueue.main.async {
      if #available(iOS 16.0, *) {
        UNUserNotificationCenter.current().setBadgeCount(safeCount) { error in
          DispatchQueue.main.async {
            result(error == nil)
          }
        }
      } else {
        UIApplication.shared.applicationIconBadgeNumber = safeCount
        result(true)
      }
    }
  }

  private func checkNotificationPermissionStatus(result: @escaping FlutterResult) {
    UNUserNotificationCenter.current().getNotificationSettings { settings in
      DispatchQueue.main.async {
        result(self.mapSettings(settings))
      }
    }
  }

  private func requestNotificationPermission(result: @escaping FlutterResult) {
    UNUserNotificationCenter.current().requestAuthorization(
      options: [.alert, .badge, .sound]
    ) { granted, _ in
      if granted {
        DispatchQueue.main.async {
          UIApplication.shared.registerForRemoteNotifications()
        }
      }
      UNUserNotificationCenter.current().getNotificationSettings { settings in
        var payload = self.mapSettings(settings)
        if granted && (payload["granted"] as? Bool) != true {
          payload["granted"] = true
          payload["status"] = "granted"
        }
        DispatchQueue.main.async {
          result(payload)
        }
      }
    }
  }

  private func mapSettings(_ settings: UNNotificationSettings) -> [String: Any] {
    let status: String
    let isGranted: Bool

    switch settings.authorizationStatus {
    case .authorized, .provisional, .ephemeral:
      status = "granted"
      isGranted = true
    case .notDetermined:
      status = "notDetermined"
      isGranted = false
    case .denied:
      status = "permanentlyDenied"
      isGranted = false
    @unknown default:
      status = "permanentlyDenied"
      isGranted = false
    }

    return [
      "granted": isGranted,
      "status": status,
    ]
  }

  private func openAppNotificationSettings(result: @escaping FlutterResult) {
    DispatchQueue.main.async {
      let urlString: String
      if #available(iOS 16.0, *) {
        urlString = UIApplication.openNotificationSettingsURLString
      } else {
        urlString = UIApplication.openSettingsURLString
      }

      guard let url = URL(string: urlString) else {
        result(false)
        return
      }

      UIApplication.shared.open(url, options: [:]) { success in
        result(success)
      }
    }
  }

  // MARK: - Apple Wallet (PassKit)

  private func handleAppleWalletMethod(
    call: FlutterMethodCall,
    result: @escaping FlutterResult
  ) {
    switch call.method {
    case "canAddPasses":
      DispatchQueue.main.async {
        result(PKAddPassesViewController.canAddPasses())
      }
    case "addPass":
      presentAppleWalletPass(call: call, result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func presentAppleWalletPass(
    call: FlutterMethodCall,
    result: @escaping FlutterResult
  ) {
    DispatchQueue.main.async { [weak self] in
      guard let self = self else {
        result(
          FlutterError(
            code: "INTERNAL_ERROR",
            message: "AppDelegate unavailable.",
            details: nil
          )
        )
        return
      }

      guard PKAddPassesViewController.canAddPasses() else {
        result(
          FlutterError(
            code: "UNAVAILABLE",
            message: "Apple Wallet is not available on this device.",
            details: nil
          )
        )
        return
      }

      if self.pendingApplePassResult != nil {
        result(
          FlutterError(
            code: "ALREADY_IN_PROGRESS",
            message: "An Apple Wallet sheet is already being presented.",
            details: nil
          )
        )
        return
      }

      let typedData: FlutterStandardTypedData?
      if let args = call.arguments as? [String: Any] {
        typedData = args["passData"] as? FlutterStandardTypedData
      } else {
        typedData = call.arguments as? FlutterStandardTypedData
      }

      guard let passBytes = typedData?.data, !passBytes.isEmpty else {
        result(
          FlutterError(
            code: "INVALID_ARGUMENTS",
            message: "Missing or empty .pkpass data.",
            details: nil
          )
        )
        return
      }

      let pass: PKPass
      do {
        pass = try PKPass(data: passBytes)
      } catch {
        result(
          FlutterError(
            code: "INVALID_PASS",
            message: "Invalid Apple Wallet pass: \(error.localizedDescription)",
            details: nil
          )
        )
        return
      }

      guard let addPassesVC = PKAddPassesViewController(pass: pass) else {
        result(
          FlutterError(
            code: "PRESENTATION_FAILED",
            message: "Unable to create Apple Wallet pass view controller.",
            details: nil
          )
        )
        return
      }

      guard let presenter = self.topMostViewController() else {
        result(
          FlutterError(
            code: "PRESENTATION_FAILED",
            message: "No active view controller found to present Apple Wallet.",
            details: nil
          )
        )
        return
      }

      addPassesVC.delegate = self
      addPassesVC.isModalInPresentation = true
      self.pendingApplePassResult = result
      presenter.present(addPassesVC, animated: true, completion: nil)
    }
  }

  private func topMostViewController() -> UIViewController? {
    let windowScenes = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
    let activeScene = windowScenes.first(where: { $0.activationState == .foregroundActive })
      ?? windowScenes.first(where: { $0.activationState == .foregroundInactive })
      ?? windowScenes.first

    let keyWindow = activeScene?.windows.first(where: { $0.isKeyWindow })
      ?? activeScene?.windows.first
      ?? self.window

    guard var top = keyWindow?.rootViewController else { return nil }
    while let presented = top.presentedViewController {
      top = presented
    }
    return top
  }

  private func finishPendingApplePassResult(_ value: Any?) {
    let callback = pendingApplePassResult
    pendingApplePassResult = nil
    callback?(value)
  }

  func addPassesViewControllerDidFinish(_ controller: PKAddPassesViewController) {
    if controller.presentingViewController != nil {
      controller.dismiss(animated: true) { [weak self] in
        self?.finishPendingApplePassResult(true)
      }
    } else {
      finishPendingApplePassResult(true)
    }
  }
}
