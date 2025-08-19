import SwiftUI

/// Centralized design constants for consistent styling across the app
struct DesignConstants {
    
    // MARK: - Opacity Values
    struct Opacity {
        // Glass-like transparency levels with improved readability
        static let primaryBackground: Double = 0.75      // Main popup background
        static let surfaceBackground: Double = 0.85      // Input area background
        static let tertiaryBackground: Double = 0.8      // Skill button background
        static let secondaryBackground: Double = 0.88    // Result section background
        static let dropdownBackground: Double = 0.85     // Dropdown background
        static let glassyOverlay: Double = 0.15          // Additional glass overlay
        
        // Border and stroke opacities
        static let primaryBorder: Double = 0.3           // Main borders
        static let secondaryBorder: Double = 0.2         // Subtle borders
        
        // Text and UI element opacities
        static let disabledText: Double = 0.4
        static let placeholderText: Double = 0.6
        static let shimmerEffect: Double = 0.8
    }
    
    // MARK: - Blur Effects
    struct Blur {
        static let glassBackground: CGFloat = 35         // Enhanced glass-like background blur
        static let subtleBlur: CGFloat = 25              // Enhanced subtle blur effects
        static let shimmerBlur: CGFloat = 6              // Enhanced shimmer effect blur
        static let strongBlur: CGFloat = 45              // Strong blur for maximum readability
    }
    
    // MARK: - Corner Radius
    struct CornerRadius {
        static let small: CGFloat = 6
        static let medium: CGFloat = 8
        static let large: CGFloat = 12
        static let button: CGFloat = 8
    }
    
    // MARK: - Spacing
    struct Spacing {
        static let xs: CGFloat = 4
        static let small: CGFloat = 8
        static let medium: CGFloat = 12
        static let large: CGFloat = 16
        static let xl: CGFloat = 20
    }
    
    // MARK: - Shadow
    struct Shadow {
        static let defaultOpacity: Double = 0.25
        static let defaultRadius: CGFloat = 20
        static let defaultX: CGFloat = 0
        static let defaultY: CGFloat = 8
    }
    
    // MARK: - Animation Duration
    struct Animation {
        static let fast: Double = 0.15
        static let standard: Double = 0.2
        static let slow: Double = 0.3
        static let shimmer: Double = 1.8
        static let breathe: Double = 3.0
    }
}

/// Glass-like visual effect modifier
struct GlassEffect: ViewModifier {
    let backgroundColor: Color
    let opacity: Double
    let blur: CGFloat
    
    func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    // Base background with blur
                    backgroundColor
                        .opacity(opacity)
                        .blur(radius: blur)
                    
                    // Subtle glass overlay
                    backgroundColor
                        .opacity(DesignConstants.Opacity.glassyOverlay)
                }
            )
    }
}

extension View {
    /// Apply glass-like transparency effect
    func glassEffect(
        backgroundColor: Color,
        opacity: Double = DesignConstants.Opacity.primaryBackground,
        blur: CGFloat = DesignConstants.Blur.glassBackground
    ) -> some View {
        self.modifier(GlassEffect(
            backgroundColor: backgroundColor,
            opacity: opacity,
            blur: blur
        ))
    }
}
