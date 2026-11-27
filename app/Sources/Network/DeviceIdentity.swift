import Foundation
#if canImport(Darwin)
import Darwin
#endif

/// 设备身份。字段名与原版 XXLocalNetService 提交给 device_info 的完全一致：
/// did / sv / v / dt / ts / sn。
struct DeviceIdentity {
    /// 设备唯一标识。
    ///
    /// 原版用 uniqueIdentifier（UDID），iOS 7 之后 Apple 已废弃，
    /// 只有越狱设备还能取到。这里按优先级取：
    /// 1. UserDefaults 里 daemon 写入的值
    /// 2. sysctl 的 iOSPlatformUUID
    /// 3. 空串
    let uniqueID: String
    /// 系统版本，如 18.5。
    let systemVersion: String
    /// 软件版本（app 版本）。
    let softwareVersion: String
    /// 设备型号，如 iPhone16,2。
    let deviceType: String
    /// 序列号。
    let serialNumber: String

    /// 从设备读取。
    static func current(bundle: Bundle = .main) -> DeviceIdentity {
        let vendorID = UserDefaults.standard.string(forKey: "UniqueDeviceID")
            ?? UserDefaults.standard.string(forKey: "uniqueIdentifier")
            ?? platformUUID()
        let serial = UserDefaults.standard.string(forKey: "serialNumber") ?? ""
        return DeviceIdentity(
            uniqueID: vendorID,
            systemVersion: systemVersionString(),
            softwareVersion: bundle.infoDictionary?["CFBundleShortVersionString"] as? String ?? "",
            deviceType: machineIdentifier(),
            serialNumber: serial
        )
    }

    /// 机型标识。uname 的 machine 字段在 arm64 上是 iPhone16,2 这种。
    private static func machineIdentifier() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let machine = withUnsafePointer(to: &systemInfo.machine) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
        return machine
    }

    /// 系统版本。uname 的 version 字段。
    private static func systemVersionString() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let version = withUnsafePointer(to: &systemInfo.version) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
        return version
    }

    /// vendor 标识。sysctl 的 iOSPlatformUUID。
    private static func platformUUID() -> String {
        #if canImport(Darwin)
        var uuid = [CChar](repeating: 0, count: 37)
        var size = 36
        let key = "iOSPlatformUUID"
        let ok = sysctlbyname(key, &uuid, &size, nil, 0)
        return ok == 0 ? String(cString: uuid) : ""
        #else
        return ""
        #endif
    }
}
