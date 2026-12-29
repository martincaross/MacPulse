import Foundation
import AppKit

public enum ActionResult: Sendable, Equatable {
    case requestedGracefulQuit
    case requestedForceQuit
    case blockedProtected(reason: String)
    case processNotFound
    case failed(reason: String)
}

public protocol ProcessTerminating: Sendable {
    func terminate(pid: Int32, force: Bool) -> Bool
}

public struct WorkspaceProcessTerminator: ProcessTerminating {
    public init() {}

    public func terminate(pid: Int32, force: Bool) -> Bool {
        if let app = NSRunningApplication(processIdentifier: pid) {
            return force ? app.forceTerminate() : app.terminate()
        }
        let sig: Int32 = force ? SIGKILL : SIGTERM
        return kill(pid, sig) == 0
    }
}

public struct AppActionController: Sendable {
    private let terminator: any ProcessTerminating
    private let ownPID: Int32

    public init(terminator: any ProcessTerminating = WorkspaceProcessTerminator(), ownPID: Int32 = getpid()) {
        self.terminator = terminator
        self.ownPID = ownPID
    }

    public func closeApp(_ app: GroupedAppUsage, force: Bool = false) -> ActionResult {
        if app.closeSafety == .systemProtected || app.isSystemGroup {
            return .blockedProtected(reason: "\(app.displayName) está protegida porque es necesaria para macOS o para MacPulse.")
        }
        if app.allPIDs.contains(ownPID) || app.primaryPID == ownPID {
            return .blockedProtected(reason: "MacPulse no puede cerrarse a sí misma desde la lista de apps.")
        }
        guard !app.allPIDs.isEmpty || app.primaryPID != nil else {
            return .processNotFound
        }

        // Prefer terminating the primary GUI PID first so macOS handles graceful document saving.
        var succeeded = false
        if let primary = app.primaryPID {
            if terminator.terminate(pid: primary, force: force) {
                succeeded = true
            }
        }

        if force {
            for pid in app.allPIDs where pid != app.primaryPID && pid != ownPID {
                if terminator.terminate(pid: pid, force: true) {
                    succeeded = true
                }
            }
        } else if !succeeded {
            for pid in app.allPIDs where pid != ownPID {
                if terminator.terminate(pid: pid, force: false) {
                    succeeded = true
                    break
                }
            }
        }

        if succeeded {
            return force ? .requestedForceQuit : .requestedGracefulQuit
        }
        return .failed(reason: "No se pudo cerrar \(app.displayName). Es posible que ya esté cerrada.")
    }
}
