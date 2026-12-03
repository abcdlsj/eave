import Foundation
import Observation
import ServiceManagement

protocol LaunchAtLoginBackend {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
    func openSystemSettingsLoginItems()
}

private struct SystemLaunchAtLoginBackend: LaunchAtLoginBackend {
    var status: SMAppService.Status {
        SMAppService.mainApp.status
    }

    func register() throws {
        try SMAppService.mainApp.register()
    }

    func unregister() throws {
        try SMAppService.mainApp.unregister()
    }

    func openSystemSettingsLoginItems() {
        SMAppService.openSystemSettingsLoginItems()
    }
}

/// Native SMAppService wrapper for managing Launch at Login without external dependencies.
@MainActor
@Observable
final class LaunchAtLoginService {
    private let backend: any LaunchAtLoginBackend
    private var lastKnownStatus: SMAppService.Status?

    private(set) var isEnabled: Bool = false
    private(set) var requiresApproval: Bool = false
    private(set) var lastError: String?

    init(backend: any LaunchAtLoginBackend = SystemLaunchAtLoginBackend()) {
        self.backend = backend
        refresh()
    }

    func refresh() {
        let currentStatus = backend.status
        if let previousStatus = lastKnownStatus, previousStatus != currentStatus {
            lastError = nil
        }
        lastKnownStatus = currentStatus
        isEnabled = currentStatus == .enabled
        requiresApproval = currentStatus == .requiresApproval
    }

    func setEnabled(_ enabled: Bool) {
        lastError = nil
        do {
            if enabled {
                try backend.register()
            } else {
                try backend.unregister()
            }
        } catch {
            lastError = error.localizedDescription
        }
        refresh()
    }

    func openLoginItemsSettings() {
        backend.openSystemSettingsLoginItems()
    }
}
