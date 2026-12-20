import SwiftUI
import WidowGlowCore

struct KeyboardPreviewView: View {
    let matrix: KeyboardMatrix
    var selected: KeyCap? = nil
    var onSelect: ((KeyCap) -> Void)? = nil
    var compact: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 2 : 4) {
            ForEach(0..<KeyboardMatrix.rows, id: \.self) { row in
                HStack(spacing: compact ? 2 : 4) {
                    ForEach(0..<KeyboardMatrix.cols, id: \.self) { col in
                        cell(row: row, col: col)
                    }
                }
            }
        }
        .padding(8)
        .background(Color.black.opacity(0.85))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    @ViewBuilder
    private func cell(row: Int, col: Int) -> some View {
        let key = USQWERTYLayout.key(row: row, col: col)
        let color = matrix[row, col]
        let size: CGFloat = compact ? 10 : 22
        RoundedRectangle(cornerRadius: 2)
            .fill(key == nil ? Color.white.opacity(0.04) : Color(color))
            .frame(width: size, height: size)
            .overlay(
                RoundedRectangle(cornerRadius: 2)
                    .stroke(selected?.row == row && selected?.col == col ? Color.white : Color.clear, lineWidth: 1)
            )
            .overlay {
                if !compact, let key {
                    Text(shortLabel(key.label))
                        .font(.system(size: 6, weight: .medium, design: .monospaced))
                        .foregroundStyle(luma(color) > 140 ? Color.black : Color.white)
                        .minimumScaleFactor(0.4)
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
        if label.count <= 3 { return label }
        return String(label.prefix(3))
    }

    private func luma(_ color: WidowGlowCore.RGBColor) -> Int {
        Int(color.r) * 3 + Int(color.g) * 6 + Int(color.b)
    }
}
