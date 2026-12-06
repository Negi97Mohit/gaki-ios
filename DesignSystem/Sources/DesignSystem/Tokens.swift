import SwiftUI
import UIKit

/// Brand tokens carried over from GAKI web: teal #4FD1C5 accent on near-black.
public enum GakiColor {
    public static let accent = Color(red: 79 / 255, green: 209 / 255, blue: 197 / 255)
    public static let live = Color(red: 1.0, green: 0.27, blue: 0.23)

    public static let background = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 11 / 255, green: 15 / 255, blue: 16 / 255, alpha: 1)
            : UIColor(red: 0.97, green: 0.98, blue: 0.98, alpha: 1)
    })

    public static let surface = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 22 / 255, green: 28 / 255, blue: 30 / 255, alpha: 1)
            : UIColor.white
    })
}

public enum GakiSpacing {
    public static let xs: CGFloat = 4
    public static let s: CGFloat = 8
    public static let m: CGFloat = 12
    public static let l: CGFloat = 16
    public static let xl: CGFloat = 24
}

public enum GakiRadius {
    public static let s: CGFloat = 8
    public static let m: CGFloat = 14
    public static let l: CGFloat = 22
}

/// Spring presets. Computed so they stay safe under Swift 6 strict concurrency.
public enum GakiMotion {
    public static var spring: Animation { .spring(response: 0.42, dampingFraction: 0.82) }
    public static var snappy: Animation { .spring(response: 0.3, dampingFraction: 0.86) }
    public static var gentle: Animation { .spring(response: 0.9, dampingFraction: 0.88) }
}
