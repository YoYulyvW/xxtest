import SwiftUI

/// 设备信息与远控。
///
/// 原版对应 `XXTEMoreMoreView` 里的"设备与远控"页：
/// - 读 `deviceinfo` 拿设备信息
/// - 读 `device_auth_info` 拿授权过期时间
/// - `open_remote_access` / `close_remote_access` / `is_remote_access_opened`
///   控制远控
///
/// 授权那部分复刻版不做（见 `FeatureGate`），只留设备信息与远控。
struct DeviceView: View {
    @StateObject private var model = DeviceModel()

    var body: some View {
        NavigationView {
            List {
                Section(header: Text(L("Device Info"))) {
                    infoRow(L("Device Model"), model.deviceType)
                    infoRow(L("iOS Version"), model.systemVersion)
                    infoRow(L("Version"), model.softwareVersion)
                    infoRow("UDID", model.uniqueID)
                    infoRow(L("Serial Number"), model.serialNumber)
                    if let expiry = model.expirationDate {
                        infoRow(L("Expired At"), expiry)
                    }
                }

                Section(header: Text(L("Remote Access"))) {
                    Toggle(L("Remote Access"), isOn: Binding(
                        get: { model.remoteAccessOpen },
                        set: { model.setRemoteAccess($0) }
                    ))
                    .disabled(model.isBusy)

                    if model.daemonAvailable {
                        Label(L("Daemon Running"), systemImage: "bolt.fill")
                            .foregroundColor(.green)
                    } else {
                        Label(L("Daemon Unreachable"), systemImage: "bolt.slash")
                            .foregroundColor(.orange)
                    }
                }

                if let err = model.errorMessage {
                    Section {
                        Text(err)
                            .font(.caption)
                            .foregroundColor(.red)
                    }
                }
            }
            .navigationTitle(L("Device"))
            .onAppear { model.refresh() }
        }
        .navigationViewStyle(.stack)
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.trailing)
        }
    }
}

/// 设备信息模型。
final class DeviceModel: ObservableObject {
    @Published var uniqueID: String = ""
    @Published var systemVersion: String = ""
    @Published var softwareVersion: String = ""
    @Published var deviceType: String = ""
    @Published var serialNumber: String = ""
    @Published var expirationDate: String?
    @Published var remoteAccessOpen: Bool = false
    @Published var isBusy: Bool = false
    @Published var errorMessage: String?

    private let daemon: DaemonClient
    private let identity: DeviceIdentity

    init() {
        let definitions = AppDefinitions()
        self.daemon = DaemonClient(definitions: definitions)
        let device = DeviceIdentity.current()
        self.identity = device
        self.uniqueID = device.uniqueID
        self.systemVersion = device.systemVersion
        self.softwareVersion = device.softwareVersion
        self.deviceType = device.deviceType
        self.serialNumber = device.serialNumber
    }

    var daemonAvailable: Bool { daemon.isAvailable }

    func refresh() {
        isBusy = true
        daemon.deviceInfo { [weak self] outcome in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isBusy = false
                switch outcome {
                case .success(let data):
                    self.errorMessage = nil
                    if let sn = data["sn"] as? String, !sn.isEmpty { self.serialNumber = sn }
                    if let model = data["model"] as? String, !model.isEmpty { self.deviceType = model }
                    if let sv = data["sv"] as? String, !sv.isEmpty { self.systemVersion = sv }
                case .failure(let error):
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }

    func setRemoteAccess(_ open: Bool) {
        isBusy = true
        daemon.setRemoteAccess(open) { [weak self] outcome in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isBusy = false
                switch outcome {
                case .success:
                    self.remoteAccessOpen = open
                    self.errorMessage = nil
                case .failure(let error):
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }
}
