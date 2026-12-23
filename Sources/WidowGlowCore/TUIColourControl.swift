import Foundation

public enum TUIColourControl {
    public static let palette: [RGBColor] = [
        .red, .orange, .yellow, .green, .cyan, .blue, .magenta,
        RGBColor(r: 255, g: 64, b: 160), .white, RGBColor(r: 80, g: 160, b: 255)
    ]

    public static func nextColor(after color: RGBColor) -> RGBColor {
        if let index = palette.firstIndex(of: color) {
            return palette[(index + 1) % palette.count]
        }
        return palette[0]
    }

    public static func applyBaseKey(tab: Int, settings: inout LightingSettings) {
        if tab == 0 {
            settings.selectStaticColor(nextColor(after: settings.staticColor))
        } else {
            settings.pattern.baseColor = nextColor(after: settings.pattern.baseColor)
        }
    }
}
