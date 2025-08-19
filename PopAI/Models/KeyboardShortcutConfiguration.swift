import Foundation
import AppKit

// MARK: - Keyboard Shortcut Configuration
class KeyboardShortcutConfiguration: ObservableObject {
    static let shared = KeyboardShortcutConfiguration()
    
    // Keys for UserDefaults storage
    private let mainPopupShortcutKey = "mimo.shortcuts.mainPopup"
    private let compactTranslateShortcutKey = "mimo.shortcuts.compactTranslate"
    
    // Default shortcuts
    private let defaultMainPopupShortcut = KeyboardShortcut(keyCode: 0x31, modifiers: .option, displayName: "⌥Space")
    private let defaultCompactTranslateShortcut = KeyboardShortcut(keyCode: 0x31, modifiers: .control, displayName: "⌃Space")
    
    @Published var mainPopupShortcut: KeyboardShortcut
    @Published var compactTranslateShortcut: KeyboardShortcut
    
    private init() {
        // Load shortcuts from UserDefaults or use defaults
        self.mainPopupShortcut = Self.loadShortcut(key: mainPopupShortcutKey) ?? defaultMainPopupShortcut
        self.compactTranslateShortcut = Self.loadShortcut(key: compactTranslateShortcutKey) ?? defaultCompactTranslateShortcut
    }
    
    // Save shortcuts to UserDefaults
    func save() {
        Self.saveShortcut(mainPopupShortcut, key: mainPopupShortcutKey)
        Self.saveShortcut(compactTranslateShortcut, key: compactTranslateShortcutKey)
        
        // Post notification to update event monitors
        NotificationCenter.default.post(name: .keyboardShortcutsChanged, object: nil)
    }
    
    // Reset to defaults
    func resetToDefaults() {
        mainPopupShortcut = defaultMainPopupShortcut
        compactTranslateShortcut = defaultCompactTranslateShortcut
        save()
    }
    
    // Helper methods for UserDefaults
    private static func saveShortcut(_ shortcut: KeyboardShortcut, key: String) {
        if let data = try? JSONEncoder().encode(shortcut) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
    
    private static func loadShortcut(key: String) -> KeyboardShortcut? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(KeyboardShortcut.self, from: data)
    }
}

// MARK: - Keyboard Shortcut Model
struct KeyboardShortcut: Codable, Equatable {
    let keyCode: UInt16
    let modifiers: NSEvent.ModifierFlags
    let displayName: String
    
    // Common key codes
    static let keyCodes: [String: UInt16] = [
        "Space": 0x31,
        "Return": 0x24,
        "Tab": 0x30,
        "Delete": 0x33,
        "Escape": 0x35,
        "A": 0x00, "B": 0x0B, "C": 0x08, "D": 0x02, "E": 0x0E,
        "F": 0x03, "G": 0x05, "H": 0x04, "I": 0x22, "J": 0x26,
        "K": 0x28, "L": 0x25, "M": 0x2E, "N": 0x2D, "O": 0x1F,
        "P": 0x23, "Q": 0x0C, "R": 0x0F, "S": 0x01, "T": 0x11,
        "U": 0x20, "V": 0x09, "W": 0x0D, "X": 0x07, "Y": 0x10,
        "Z": 0x06,
        "1": 0x12, "2": 0x13, "3": 0x14, "4": 0x15, "5": 0x17,
        "6": 0x16, "7": 0x1A, "8": 0x1C, "9": 0x19, "0": 0x1D,
        "F1": 0x7A, "F2": 0x78, "F3": 0x63, "F4": 0x76, "F5": 0x60,
        "F6": 0x61, "F7": 0x62, "F8": 0x64, "F9": 0x65, "F10": 0x6D,
        "F11": 0x67, "F12": 0x6F
    ]
    
    // Check if a key event matches this shortcut
    func matches(event: NSEvent) -> Bool {
        return event.keyCode == keyCode && event.modifierFlags.intersection([.command, .option, .control, .shift]) == modifiers
    }
    
    // Create display name from components
    static func createDisplayName(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> String {
        var symbols: [String] = []
        
        if modifiers.contains(.control) { symbols.append("⌃") }
        if modifiers.contains(.option) { symbols.append("⌥") }
        if modifiers.contains(.shift) { symbols.append("⇧") }
        if modifiers.contains(.command) { symbols.append("⌘") }
        
        // Find key name for keyCode
        let keyName = keyCodes.first(where: { $0.value == keyCode })?.key ?? "Key\(keyCode)"
        symbols.append(keyName)
        
        return symbols.joined()
    }
}

// Extension for Codable support of NSEvent.ModifierFlags
extension NSEvent.ModifierFlags: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(UInt.self)
        self.init(rawValue: rawValue)
    }
    
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(self.rawValue)
    }
}

// Notification for shortcut changes
extension Notification.Name {
    static let keyboardShortcutsChanged = Notification.Name("keyboardShortcutsChanged")
}
