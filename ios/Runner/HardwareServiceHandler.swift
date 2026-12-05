import Flutter
import UIKit
import LocalAuthentication
import Security
import SystemConfiguration
import Darwin

class HardwareServiceHandler {
  static let CHANNEL = "com.intelliattend.faculty/hardware"

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: CHANNEL,
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler(handle)
  }

  static func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "isAutoTimeEnabled":
      // iOS does not expose a public API for auto time setting.
      // Security relies on server-anchored clock drift detection instead.
      result(true)

    case "isAutoTimeZoneEnabled":
      // On iOS 16+ the time zone automatic setting is not publicly queryable.
      // We rely on the timezone offset check in Dart (IST enforcement).
      result(true)

    case "getMonotonicTime":
      let uptime = ProcessInfo.processInfo.systemUptime
      // systemUptime is in seconds (TimeInterval = Double), convert to ms
      result(Int(uptime * 1000))

    case "openDateSettings":
      if let url = URL(string: UIApplication.openSettingsURLString) {
        if UIApplication.shared.canOpenURL(url) {
          UIApplication.shared.open(url, options: [:], completionHandler: nil)
          result(true)
        } else {
          result(false)
        }
      } else {
        result(false)
      }

    case "generateKeyPair":
      generateKey(result: result)

    case "signPayload":
      guard let args = call.arguments as? [String: Any],
            let data = args["data"] as? String else {
        result(nil)
        return
      }
      signPayload(data: data, result: result)

    case "getPublicKey":
      getPublicKey(result: result)

    case "isKeyPairGenerated":
      isKeyPairGenerated(result: result)

    case "deleteKeyPair":
      deleteKeyPair(result: result)

    case "getDeviceFingerprint", "getDeviceId":
      result(deviceIdentifier())

    case "getDeviceMetadata":
      result(deviceMetadata())

    case "getDeviceName":
      result(UIDevice.current.model)

    case "getCpuArchitecture":
      result(cpuArchitecture())

    case "getScreenResolution":
      result(screenResolution())

    case "getLocalIpAddress":
      result(localIpAddress())

    case "getNetworkType":
      result(networkType())

    case "hasScreenLock":
      result(hasScreenLock())

    case "isDeviceRooted":
      result(isJailbroken())

    case "getIntegrityToken":
      // App Attest requires a server-issued challenge and an entitlements
      // review; until that is deployed, report an explicit unsupported error
      // so Dart never treats a placeholder as a real integrity assertion.
      result("error_unsupported_ios")

    case "getAttestationCertChain":
      // Secure Enclave keys do not expose an X.509 chain. Device identity is
      // established with signed payloads instead.
      result([String]())

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - Device identity / posture

  private static func deviceIdentifier() -> String {
    if let id = UIDevice.current.identifierForVendor?.uuidString, !id.isEmpty {
      return id
    }
    return "ios-unknown"
  }

  private static func deviceMetadata() -> [String: Any] {
    let device = UIDevice.current
    return [
      "device_id": deviceIdentifier(),
      "model": device.model,
      "manufacturer": "Apple",
      "brand": "Apple",
      "os_version": device.systemVersion,
      "sdkVersion": device.systemVersion,
    ]
  }

  private static func cpuArchitecture() -> String {
    var systemInfo = utsname()
    uname(&systemInfo)
    let machine = withUnsafePointer(to: &systemInfo.machine) {
      $0.withMemoryRebound(to: CChar.self, capacity: 1) {
        String(cString: $0)
      }
    }
    return machine.isEmpty ? "arm64" : machine
  }

  private static func screenResolution() -> String {
    let bounds = UIScreen.main.bounds
    let scale = UIScreen.main.scale
    let width = Int(bounds.width * scale)
    let height = Int(bounds.height * scale)
    return "\(width)x\(height)"
  }

  private static func localIpAddress() -> String {
    var address: String?
    var ifaddr: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return "" }
    defer { freeifaddrs(ifaddr) }

    var pointer: UnsafeMutablePointer<ifaddrs>? = first
    while let current = pointer {
      let interface = current.pointee
      let family = interface.ifa_addr.pointee.sa_family
      if family == UInt8(AF_INET) {
        let name = String(cString: interface.ifa_name)
        if name == "en0" || name == "pdp_ip0" {
          var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
          let result = getnameinfo(
            interface.ifa_addr,
            socklen_t(interface.ifa_addr.pointee.sa_len),
            &hostname,
            socklen_t(hostname.count),
            nil,
            0,
            NI_NUMERICHOST
          )
          if result == 0 {
            address = String(cString: hostname)
            break
          }
        }
      }
      pointer = interface.ifa_next
    }
    return address ?? ""
  }

  private static func networkType() -> String {
    var zeroAddress = sockaddr_in()
    zeroAddress.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    zeroAddress.sin_family = sa_family_t(AF_INET)

    guard let reachability = SCNetworkReachabilityCreateWithAddress(
      nil,
      UnsafePointer<sockaddr>(&zeroAddress)
    ) else {
      return "unknown"
    }

    var flags = SCNetworkReachabilityFlags()
    guard SCNetworkReachabilityGetFlags(reachability, &flags) else {
      return "unknown"
    }
    if flags.contains(.isWWAN) { return "cellular" }
    if flags.contains(.reachable) { return "wifi" }
    return "unknown"
  }

  private static func hasScreenLock() -> Bool {
    let context = LAContext()
    return context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
  }

  private static func isJailbroken() -> Bool {
    #if targetEnvironment(simulator)
    return false
    #else
    let suspiciousPaths = [
      "/Applications/Cydia.app",
      "/Library/MobileSubstrate/MobileSubstrate.dylib",
      "/bin/bash",
      "/usr/sbin/sshd",
      "/etc/apt",
      "/private/var/lib/apt",
      "/usr/bin/cycript",
      "/usr/local/bin/cycript",
      "/usr/lib/libcycript.dylib",
    ]
    for path in suspiciousPaths where FileManager.default.fileExists(atPath: path) {
      return true
    }

    if let cydia = URL(string: "cydia://package/com.example.package"),
       UIApplication.shared.canOpenURL(cydia) {
      return true
    }

    // Sandbox escape probe: writing outside the app container is only
    // possible on a compromised device.
    let probe = "/private/intelliattend_jailbreak_probe"
    do {
      try "probe".write(toFile: probe, atomically: true, encoding: .utf8)
      try FileManager.default.removeItem(atPath: probe)
      return true
    } catch {
      return false
    }
    #endif
  }

  // MARK: - Keychain-backed Key Management

  private static let keyTag = "com.intelliattend.faculty.hardwareKey"

  private static func generateKey(result: @escaping FlutterResult) {
    DispatchQueue.global(qos: .userInitiated).async {
      // Re-enrollment must replace any previous key rather than fail on a
      // duplicate tag.
      let deleteQuery: [String: Any] = [
        kSecClass as String: kSecClassKey,
        kSecAttrApplicationTag as String: keyTag.data(using: .utf8)!,
      ]
      SecItemDelete(deleteQuery as CFDictionary)

      let attributes: [String: Any] = [
        kSecClass as String: kSecClassKey,
        kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
        kSecAttrKeySizeInBits as String: 256,
        kSecAttrTokenID as String: kSecAttrTokenIDSecureEnclave,
        kSecPrivateKeyAttrs as String: [
          kSecAttrIsPermanent as String: true,
          kSecAttrApplicationTag as String: keyTag.data(using: .utf8)!,
          kSecAttrAccessControl as String: SecAccessControlCreateWithFlags(
            nil,
            kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            .privateKeyUsage,
            nil
          )!,
        ] as [String: Any],
      ]

      var error: Unmanaged<CFError>?
      guard SecKeyCreateRandomKey(attributes as CFDictionary, &error) != nil else {
        result(false)
        return
      }
      result(true)
    }
  }

  private static func signPayload(data: String, result: @escaping FlutterResult) {
    DispatchQueue.global(qos: .userInitiated).async {
      let query: [String: Any] = [
        kSecClass as String: kSecClassKey,
        kSecAttrKeyClass as String: kSecAttrKeyClassPrivate,
        kSecAttrApplicationTag as String: keyTag.data(using: .utf8)!,
        kSecReturnRef as String: true,
      ]

      var item: CFTypeRef?
      let status = SecItemCopyMatching(query as CFDictionary, &item)
      guard status == errSecSuccess, let privateKey = item as? SecKey else {
        result(nil)
        return
      }

      let algorithm: SecKeyAlgorithm = .ecdsaSignatureMessageX962SHA256
      guard SecKeyIsAlgorithmSupported(privateKey, .sign, algorithm) else {
        result(nil)
        return
      }

      var signError: Unmanaged<CFError>?
      guard let signature = SecKeyCreateSignature(
        privateKey,
        algorithm,
        data.data(using: .utf8)! as CFData,
        &signError
      ) as? Data else {
        result(nil)
        return
      }

      result(signature.base64EncodedString())
    }
  }

  private static func getPublicKey(result: @escaping FlutterResult) {
    DispatchQueue.global(qos: .userInitiated).async {
      let query: [String: Any] = [
        kSecClass as String: kSecClassKey,
        kSecAttrKeyClass as String: kSecAttrKeyClassPrivate,
        kSecAttrApplicationTag as String: keyTag.data(using: .utf8)!,
        kSecReturnRef as String: true,
      ]

      var item: CFTypeRef?
      let status = SecItemCopyMatching(query as CFDictionary, &item)
      guard status == errSecSuccess, let privateKey = item as? SecKey else {
        result(nil)
        return
      }

      guard let publicKey = SecKeyCopyPublicKey(privateKey) else {
        result(nil)
        return
      }

      var error: Unmanaged<CFError>?
      guard let data = SecKeyCopyExternalRepresentation(publicKey, &error) as? Data else {
        result(nil)
        return
      }

      result(data.base64EncodedString())
    }
  }

  private static func isKeyPairGenerated(result: @escaping FlutterResult) {
    let query: [String: Any] = [
      kSecClass as String: kSecClassKey,
      kSecAttrApplicationTag as String: keyTag.data(using: .utf8)!,
      kSecReturnRef as String: false,
    ]
    let status = SecItemCopyMatching(query as CFDictionary, nil)
    result(status == errSecSuccess)
  }

  private static func deleteKeyPair(result: @escaping FlutterResult) {
    let query: [String: Any] = [
      kSecClass as String: kSecClassKey,
      kSecAttrApplicationTag as String: keyTag.data(using: .utf8)!,
    ]
    SecItemDelete(query as CFDictionary)
    result(true)
  }
}
