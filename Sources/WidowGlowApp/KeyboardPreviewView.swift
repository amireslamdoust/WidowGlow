import SwiftUI
import WidowGlowCore

struct KeyboardPreviewView: View {
    let matrix: KeyboardMatrix
    var selected: KeyCap? = nil
    var onSelect: ((KeyCap) -> Void)? = nil
    var showsLabels: Bool = true

    var body: some View {
        GeometryReader { geometry in
            let gap: CGFloat = 2
            let unit = max(14, (geometry.size.width - gap * 22) / CGFloat(KeyboardVisualLayout.totalUnits))
            VStack(alignment: .leading, spacing: gap) {
                ForEach(Array(KeyboardVisualLayout.rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: gap) {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, item in
                            keyView(item, unit: unit, gap: gap)
                        }
                    }
                }
            }
            .frame(width: geometry.size.width, alignment: .leading)
        }
        .frame(height: 148)
        .padding(8)
        .background(Color(white: 0.08), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func keyView(_ item: VisualKey, unit: CGFloat, gap: CGFloat) -> some View {
        let width = CGFloat(item.units) * unit + CGFloat(max(0, item.units - 1)) * gap
        if let row = item.row, let col = item.col {
            let color = matrix[row, col]
            let key = USQWERTYLayout.key(row: row, col: col)
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(color))
                .frame(width: width, height: unit)
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(selected?.row == row && selected?.col == col ? Color.white : Color.white.opacity(0.10), lineWidth: 1)
                )
                .overlay {
                    if showsLabels {
                        Text(item.shortLabel)
                            .font(.system(size: max(7, unit * 0.42), weight: .semibold, design: .rounded))
                            .foregroundStyle(luma(color) > 420 ? Color.black : Color.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.4)
                            .padding(.horizontal, 1)
                    }
                }
                .onTapGesture {
                    if let key {
                        onSelect?(key)
                    }
                }
                .help(item.label)
        } else {
            Color.clear.frame(width: width, height: unit)
        }
    }

    private func luma(_ color: WidowGlowCore.RGBColor) -> Int {
        Int(color.r) * 3 + Int(color.g) * 6 + Int(color.b)
    }
}
