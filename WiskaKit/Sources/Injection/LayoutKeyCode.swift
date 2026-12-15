import Carbon.HIToolbox
import CoreGraphics
import Foundation

/// Finds the key that types a letter in the current keyboard layout, for posting ⌘V/⌘C: a fixed
/// key code is the QWERTY position, which on Dvorak is ⌘K/⌘J.
enum LayoutKeyCode {
    /// The first key code (0…127) whose output, as `translate` reports it, is `character`;
    /// `fallback` when none is (a non-Latin layout, or no layout data).
    static func find(_ character: Character, fallback: CGKeyCode, translate: (CGKeyCode) -> String?) -> CGKeyCode {
        let wanted = String(character).lowercased()
        for keyCode in CGKeyCode(0)..<128 where translate(keyCode)?.lowercased() == wanted {
            return keyCode
        }
        return fallback
    }

    /// Looked up once per layout and letter.
    @MainActor private static var cache: [String: CGKeyCode] = [:]

    /// The key for `character` in the layout in use now (Text Input Sources must be read on the main thread).
    @MainActor static func current(_ character: Character, fallback: CGKeyCode) -> CGKeyCode {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let layoutPointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return fallback }
        let layoutID = TISGetInputSourceProperty(source, kTISPropertyInputSourceID)
            .map { Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String } ?? "unknown"
        let key = "\(layoutID)|\(character)"
        if let cached = cache[key] { return cached }
        let layoutData = Unmanaged<CFData>.fromOpaque(layoutPointer).takeUnretainedValue() as Data
        let keyCode = layoutData.withUnsafeBytes { raw -> CGKeyCode in
            guard let base = raw.baseAddress else { return fallback }
            let layout = base.assumingMemoryBound(to: UCKeyboardLayout.self)
            return find(character, fallback: fallback) { translate(layout, keyCode: $0) }
        }
        cache[key] = keyCode
        return keyCode
    }

    /// What `keyCode` types with ⌘ held ("Dvorak – QWERTY ⌘" switches to QWERTY then).
    private static func translate(_ layout: UnsafePointer<UCKeyboardLayout>, keyCode: CGKeyCode) -> String? {
        var deadKeys: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = UCKeyTranslate(layout, keyCode, UInt16(kUCKeyActionDisplay), UInt32((cmdKey >> 8) & 0xFF),
                                    UInt32(LMGetKbdType()), OptionBits(1 << kUCKeyTranslateNoDeadKeysBit),
                                    &deadKeys, characters.count, &length, &characters)
        guard status == noErr, length > 0 else { return nil }
        return String(utf16CodeUnits: characters, count: length)
    }
}
