import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Core

/// Whether the text would go into a password field. Secure input (macOS's guard against key
/// loggers) is system-wide: a password field left focused in one app turns it on for every app,
/// so it alone can't decide. It blocks when the focused field is a password field, when the app in
/// front is the one holding it or a terminal, or when Accessibility can't tell what the field is.
@MainActor
public enum SecureInput {
    /// Blocked, and by which app, right now.
    public static func current() -> SecureInputBlock? {
        let focused = focusedField()
        let front = focused?.pid ?? NSWorkspace.shared.frontmostApplication?.processIdentifier
        return decide(enabled: IsSecureEventInputEnabled(), focusedIsSecure: focused?.isSecure ?? nil,
                      frontPID: front, holderPID: holderPID(),
                      frontIsTerminal: isTerminal(front.flatMap { NSRunningApplication(processIdentifier: $0)?.bundleIdentifier }),
                      appName: { NSRunningApplication(processIdentifier: $0)?.localizedName })
    }

    /// `focusedIsSecure`: whether the focused field reports itself as a password field (nil:
    /// Accessibility couldn't say). `holderPID`: the process macOS lists as holding secure input (nil: none listed).
    nonisolated static func decide(enabled: Bool, focusedIsSecure: Bool?, frontPID: pid_t?, holderPID: pid_t?,
                                   frontIsTerminal: Bool = false, appName: (pid_t) -> String?) -> SecureInputBlock? {
        if focusedIsSecure == true { return SecureInputBlock(app: frontPID.flatMap(appName)) }
        guard enabled else { return nil }
        // A terminal's password prompt (`sudo`) is plain text to Accessibility, and the named holder
        // may be another app that turned secure input on later: refuse whoever is named.
        if frontIsTerminal { return SecureInputBlock(app: frontPID.flatMap(appName)) }
        // A field Accessibility can't see into may be the front app's own password field: macOS
        // names only the latest app to turn secure input on, so another holder proves nothing.
        guard focusedIsSecure == false else {
            return SecureInputBlock(app: (frontPID ?? holderPID).flatMap(appName),
                                    certain: holderPID != nil && holderPID == frontPID)
        }
        // A plain field: the holder in front still blocks (a `sudo` prompt in a terminal is a plain
        // text area to Accessibility); another app's password field doesn't block this one.
        if let holderPID, let frontPID, holderPID != frontPID { return nil }
        // The holder in front, or nothing known.
        return SecureInputBlock(app: holderPID.flatMap(appName), certain: holderPID != nil)
    }

    /// Terminals, whose password prompts Accessibility can't tell from other text.
    nonisolated static func isTerminal(_ bundleID: String?) -> Bool {
        guard let bundleID else { return false }
        return terminals.contains(bundleID)
    }

    private nonisolated static let terminals: Set<String> = [
        "com.apple.Terminal", "com.googlecode.iterm2", "dev.warp.Warp-Stable", "com.mitchellh.ghostty",
        "net.kovidgoyal.kitty", "org.alacritty", "com.github.wez.wezterm", "co.zeit.hyper",
    ]

    /// The focused element's app and whether it's a password field (AppKit, and browsers' password
    /// inputs, report the AXSecureTextField role or subrole).
    /// `isSecure` is nil when neither role nor subrole could be read (a busy app timing out):
    /// unknown, which refuses, rather than a plain field.
    private static func focusedField() -> (pid: pid_t, isSecure: Bool?)? {
        guard let element = AXSelectionReader.focusedElement() else { return nil }
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success else { return nil }
        let secure = kAXSecureTextFieldSubrole as String
        let role = string(element, kAXRoleAttribute), subrole = string(element, kAXSubroleAttribute)
        guard role != nil || subrole != nil else { return (pid, nil) }
        return (pid, role == secure || subrole == secure)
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
