import SwiftUI
import WidowGlowCore

struct KeyboardPreviewView: View {
    let matrix: KeyboardMatrix
    var selected: KeyCap? = nil
    var onSelect: ((KeyCap) -> Void)? = nil
    var showsLabels: Bool = true

    var body: some View {
        GeometryReader { geometry in
            let spacing: CGFloat = 2
            let cell = max(12, (geometry.size.width - spacing * CGFloat(KeyboardMatrix.cols - 1)) / CGFloat(KeyboardMatrix.cols))
            VStack(alignment: .leading, spacing: spacing) {
                ForEach(0..<KeyboardMatrix.rows, id: \.self) { row in
                    HStack(spacing: spacing) {
                        ForEach(0..<KeyboardMatrix.cols, id: \.self) { col in
                            cellView(row: row, col: col, size: cell)
                        }
                    }
                }
            }
            .frame(width: geometry.size.width, alignment: .leading)
        }
        .frame(height: 172)
        .padding(8)
        .background(Color.black.opacity(0.85))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    @ViewBuilder
    private func cellView(row: Int, col: Int, size: CGFloat) -> some View {
        let key = USQWERTYLayout.key(row: row, col: col)
        let color = matrix[row, col]
        RoundedRectangle(cornerRadius: 2)
            .fill(key == nil ? Color.white.opacity(0.04) : Color(color))
            .frame(width: size, height: size)
            .overlay(
                RoundedRectangle(cornerRadius: 2)
                    .stroke(selected?.row == row && selected?.col == col ? Color.white : Color.clear, lineWidth: 1)
            )
            .overlay {
                if showsLabels, let key {
                    Text(shortLabel(key.label))
                        .font(.system(size: max(6, size * 0.38), weight: .medium, design: .monospaced))
                        .foregroundStyle(luma(color) > 420 ? Color.black : Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.horizontal, 1)
                }
            }
            .onTapGesture {
                if let key {
                    onSelect?(key)
                }
            }
            .help(key?.label ?? "")
    }

    private func shortLabel(_ label: String) -> String {
        switch label {
        case "Space": return "Spc"
        case "Bksp": return "Bk"
        case "Enter": return "Ent"
        case "LShift": return "Sh"
        case "RShift": return "Sh"
        case "LCtrl": return "Ct"
        case "RCtrl": return "Ct"
        case "LCmd": return "Cmd"
        case "LAlt": return "Alt"
        case "RAlt": return "Alt"
        case "Caps": return "Cap"
        case "PrtSc": return "Prt"
        case "ScrLk": return "Scr"
        case "Pause": return "Pau"
        case "NumEnt": return "Ent"
        default:
            return label.count <= 3 ? label : String(label.prefix(3))
        }
    }

    private func luma(_ color: WidowGlowCore.RGBColor) -> Int {
        Int(color.r) * 3 + Int(color.g) * 6 + Int(color.b)
    }
}
