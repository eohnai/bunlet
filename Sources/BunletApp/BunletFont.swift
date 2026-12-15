import SwiftUI

enum BunletFont {
    static let title = Font.system(size: 13, weight: .semibold)
    static let body = Font.system(size: 13)
    static let label = Font.system(size: 12)
    static let emphasis = Font.system(size: 12, weight: .medium)
    static var metric: Font { emphasis.monospacedDigit() }
    static let caption = Font.system(size: 11)
    static let badge = Font.system(size: 11, weight: .medium)
}
