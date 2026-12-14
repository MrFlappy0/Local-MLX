import Foundation
import Observation
#if os(iOS)
import UIKit
#endif

@MainActor
@Observable
final class PlatformRuntimeMonitor {
    static let shared = PlatformRuntimeMonitor()

    private(set) var thermalState: ProcessInfo.ThermalState
    private(set) var memoryWarningCount = 0

    @ObservationIgnored
    var onMemoryWarning: (@MainActor () -> Void)?

    @ObservationIgnored
    nonisolated(unsafe) private var thermalObserver: NSObjectProtocol?
    @ObservationIgnored
    nonisolated(unsafe) private var memoryObserver: NSObjectProtocol?

    var isThermallyConstrained: Bool {
        Self.isConstrainedThermalState(thermalState)
    }

    init() {
        self.thermalState = ProcessInfo.processInfo.thermalState
        thermalObserver = NotificationCenter.default.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.thermalState = ProcessInfo.processInfo.thermalState
            }
        }

        #if os(iOS)
        memoryObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.memoryWarningCount += 1
                self.onMemoryWarning?()
            }
        }
        #endif
    }

    deinit {
        if let thermalObserver {
            NotificationCenter.default.removeObserver(thermalObserver)
        }
        if let memoryObserver {
            NotificationCenter.default.removeObserver(memoryObserver)
        }
    }

    nonisolated static func isConstrainedThermalState(_ state: ProcessInfo.ThermalState) -> Bool {
        switch state {
        case .serious, .critical:
            return true
        case .nominal, .fair:
            return false
        @unknown default:
            return false
        }
    }
}
