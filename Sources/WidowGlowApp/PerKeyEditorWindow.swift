import SwiftUI
import WidowGlowCore

struct PerKeyEditorWindow: View {
    @ObservedObject var model: AppModel
    @State private var pickerColor = Color.red

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Per-Key Editor")
                .font(.title2.weight(.semibold))
            Text("Click a key, choose a colour, then apply it to the BlackWidow V3 matrix.")
                .foregroundStyle(.secondary)
            KeyboardPreviewView(
                matrix: model.preview,
                selected: model.selectedEditorKey,
                onSelect: { key in
                    model.selectedEditorKey = key
                }
            )
            .fixedSize(horizontal: false, vertical: true)
            HStack {
                Text(model.selectedEditorKey.map { "\($0.label)  (\($0.row), \($0.col))" } ?? "No key selected")
                Spacer()
                ColorPicker("Key colour", selection: $pickerColor, supportsOpacity: false)
                    .onChange(of: pickerColor) { newValue in
                        model.editorColor = WidowGlowCore.RGBColor(newValue)
                    }
                Button("Apply") {
                    model.editorColor = WidowGlowCore.RGBColor(pickerColor)
                    model.applyEditorColor()
                }
                .disabled(model.selectedEditorKey == nil)
            }
        }
        .padding(16)
        .frame(minWidth: 680, minHeight: 320)
    }
}
