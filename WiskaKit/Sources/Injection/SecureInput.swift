import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Core

/// Whether the text would go into a password field. Secure input (macOS's guard against key
/// loggers) is system-wide: a password field left focused in one app turns it on for every app,
/// so it alone can't decide. The field being typed into does; the app holding secure input only
/// when Accessibility can't tell.
@MainActor
public enum SecureInput {
    /// Blocked, and by which app, right now.
    public static func current() -> SecureInputBlock? {
        let focused = focusedField()
        return decide(enabled: IsSecureEventInputEnabled(), focusedIsSecure: focused?.isSecure,
                      frontPID: focused?.pid ?? NSWorkspace.shared.frontmostApplication?.processIdentifier,
                      holderPID: holderPID(),
                      appName: { NSRunningApplication(processIdentifier: $0)?.localizedName })
    }

    /// `focusedIsSecure`: whether the focused field is a password field (nil: Accessibility
    /// couldn't say). `holderPID`: the process macOS lists as holding secure input (nil: none listed).
    nonisolated static func decide(enabled: Bool, focusedIsSecure: Bool?, frontPID: pid_t?, holderPID: pid_t?,
                                   appName: (pid_t) -> String?) -> SecureInputBlock? {
        if let focusedIsSecure {
            return focusedIsSecure ? SecureInputBlock(app: frontPID.flatMap(appName)) : nil
        }
        guard enabled else { return nil }
        if let holderPID, let frontPID {
            return holderPID == frontPID ? SecureInputBlock(app: appName(frontPID)) : nil
        }
        return SecureInputBlock(app: holderPID.flatMap(appName))   // nothing known: stay safe
    }

    /// The focused element's app and whether it's a password field (AppKit, and browsers' password
    /// inputs, report the AXSecureTextField role or subrole).
    private static func focusedField() -> (pid: pid_t, isSecure: Bool)? {
        guard let element = AXSelectionReader.focusedElement() else { return nil }
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success else { return nil }
        let secure = kAXSecureTextFieldSubrole as String
        return (pid, string(element, kAXRoleAttribute) == secure || string(element, kAXSubroleAttribute) == secure)
    }

    private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    /// macOS records one process as holding secure input (the latest to turn it on).
    private static func holderPID() -> pid_t? {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any],
              let pid = session["kCGSSessionSecureInputPID"] as? Int, pid > 0 else { return nil }
        return pid_t(pid)
    }
}
