import SwiftUI
import WidowGlowCore

struct KeyboardPreviewView: View {
    let matrix: KeyboardMatrix
    var selected: KeyCap? = nil
    var onSelect: ((KeyCap) -> Void)? = nil
    var showsLabels: Bool = true

    var body: some View {
        KeyboardPreviewSizer {
            GeometryReader { geometry in
                let gap = CGFloat(KeyboardVisualLayout.keyGap)
                let inset = CGFloat(KeyboardVisualLayout.previewPadding)
                let contentWidth = max(0, geometry.size.width - inset * 2)
                let unit = CGFloat(KeyboardVisualLayout.unitWidth(forContentWidth: contentWidth))
                VStack(alignment: .leading, spacing: gap) {
                    ForEach(Array(KeyboardVisualLayout.rows.enumerated()), id: \.offset) { rowIndex, row in
                        HStack(alignment: .top, spacing: gap) {
                            ForEach(Array(row.enumerated()), id: \.offset) { _, item in
                                keyView(item, unit: unit, gap: gap)
                            }
                        }
                        .frame(height: unit, alignment: .top)
                        .zIndex(Double(KeyboardVisualLayout.rowCount - rowIndex))
                    }
                }
                .frame(width: contentWidth, alignment: .leading)
                .padding(inset)
            }
            .background(Color(white: 0.08), in: RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )
        }
    }

    @ViewBuilder
    private func keyView(_ item: VisualKey, unit: CGFloat, gap: CGFloat) -> some View {
        let width = CGFloat(item.units) * unit + CGFloat(max(0, item.units - 1)) * gap
        if item.continuation {
            Color.clear.frame(width: width, height: unit)
        } else if let row = item.ledRow, let col = item.ledCol {
            let color = matrix[row, col]
            let key = USQWERTYLayout.key(row: row, col: col)
            let height = item.tall ? unit * 2 + gap : unit
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(color))
                .frame(width: width, height: height)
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

private struct KeyboardPreviewSizer: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 640
        let height = CGFloat(KeyboardVisualLayout.previewHeight(forOuterWidth: width))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let subview = subviews.first else { return }
        subview.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
}
