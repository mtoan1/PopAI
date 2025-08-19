import SwiftUI
import Combine

@MainActor
class ThemeManager: ObservableObject {
    @Published var currentTheme: AppTheme
    
    init() {
        // Always use dark theme
        self.currentTheme = .dark
    }
    
    func setTheme(_ theme: AppTheme) {
        // Only allow dark theme
        currentTheme = .dark
    }
    
    var effectiveColorScheme: ColorScheme {
        return .dark
    }
    
    var colors: ThemeColors {
        return DarkThemeColors()
    }
}

enum AppTheme: String, CaseIterable {
    case dark = "dark"
    
    var displayName: String {
        return "Dark"
    }
    
    var iconName: String {
        return "moon"
    }
}

// Theme color protocols and implementations
protocol ThemeColors {
    var primaryBackground: Color { get }
    var secondaryBackground: Color { get }
    var tertiaryBackground: Color { get }
    var surfaceBackground: Color { get }
    
    var primaryText: Color { get }
    var secondaryText: Color { get }
    var tertiaryText: Color { get }
    var placeholderText: Color { get }
    
    var accentPrimary: Color { get }
    var accentSecondary: Color { get }
    var success: Color { get }
    var warning: Color { get }
    var error: Color { get }
    
    var border: Color { get }
    var divider: Color { get }
    var shadow: Color { get }
    
    var skillAccent: Color { get }
    var promptAccent: Color { get }
    var selectedBackground: Color { get }
    var hoveredBackground: Color { get }
    
    // Button text colors
    var buttonTextPrimary: Color { get }
    var buttonTextSecondary: Color { get }
    var buttonTextDisabled: Color { get }
}


struct DarkThemeColors: ThemeColors {
    // Increased transparency for more floating effect
    let primaryBackground = Color(hex: "1C1C1C").opacity(0.75)
    let secondaryBackground = Color(hex: "2C2C2C").opacity(0.80)
    let tertiaryBackground = Color(hex: "3C3C3C").opacity(0.70)
    let surfaceBackground = Color(hex: "252525").opacity(0.75)
    
    let primaryText = Color.white
    let secondaryText = Color(hex: "E0E0E0")
    let tertiaryText = Color(hex: "B0B0B0")
    let placeholderText = Color(hex: "808080")
    
    let accentPrimary = Color(hex: "0A84FF")
    let accentSecondary = Color(hex: "00BFFF")
    let success = Color(hex: "30D158")
    let warning = Color(hex: "FF9F0A")
    let error = Color(hex: "FF453A")
    
    // More subtle borders
    let border = Color(hex: "444444").opacity(0.4)
    let divider = Color(hex: "333333").opacity(0.3)
    let shadow = Color.black.opacity(0.25)
    
    let skillAccent = Color(hex: "30D158")
    let promptAccent = Color(hex: "BF5AF2")
    let selectedBackground = Color(hex: "0A84FF").opacity(0.6)
    let hoveredBackground = Color(hex: "333333").opacity(0.4)
    
    // Button text colors for proper contrast
    let buttonTextPrimary = Color.white
    let buttonTextSecondary = Color(hex: "E0E0E0")
    let buttonTextDisabled = Color(hex: "666666")
}

// Color extension for hex colors (existing implementation)
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue:  Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}
