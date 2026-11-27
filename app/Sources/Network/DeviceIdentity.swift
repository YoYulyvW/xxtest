import Foundation
import UIKit

/// 设备身份。字段名与原版 `XXLocalNetService` 提交给 `device_info` 的完全一致：
/// `did` / `sv` / `v` / `dt` / `ts` / `sn`。
struct DeviceIdentity {
    /// 设备唯一标识。原版用 `uniqueIdentifier`（UDID，越狱后可得）。
    let uniqueID: String
    /// 系统版本，如 `18.5`。
    let systemVersion: String
    /// 软件版本（app 版本）。
    let softwareVersion: String
    /// 设备型号，如 `iPhone16,2`。
    let deviceType: String
    /// 序列号。
    let serialNumber: String

    /// 从设备读取。
    static func current(bundle: Bundle = .main) -> DeviceIdentity {
        var systemInfo = utsname()
        uname(&systemInfo)
        let machine = withUnsafePointer(to: &systemInfo.machine) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
        let serial = UserDefaults.standard.string(forKey: "serialNumber") ?? ""
        return DeviceIdentity(
            uniqueID: UIDevice.current.identifierForVendor?.uuidString ?? "",
            systemVersion: UIDevice.current.systemVersion,
            softwareVersion: bundle.infoDictionary?["CFBundleShortVersionString"] as? String ?? "",
            deviceType: machine,
            serialNumber: serial
        )
    }
}
