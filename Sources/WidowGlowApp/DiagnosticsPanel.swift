import SwiftUI
import WidowGlowCore

struct DiagnosticsPanel: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Full-board LED diagnostics")
                .font(.headline)
            Text("Lights every key at 100% brightness in a pure primary colour so dead or weak LEDs stand out.")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                diagnosticButton("Red", .red, .red)
                diagnosticButton("Green", .green, .green)
                diagnosticButton("Blue", .blue, .blue)
                diagnosticButton("White", .white, .white)
                Button("Off") { model.runBoardDiagnostic(.off) }
            }

            Divider()

            Text("Single-key isolation")
                .font(.headline)
            Text("Lights one matrix cell so you can check that key's red, green, and blue sub-LEDs.")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                TextField("Key name", text: $model.diagnosticKeyName)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 120)
                Toggle("Dim others", isOn: $model.diagnosticDim)
            }

            KeyboardPreviewView(
                matrix: model.preview,
                selected: USQWERTYLayout.key(named: model.diagnosticKeyName),
                onSelect: { key in
                    model.diagnosticKeyName = key.label
                },
                compact: false
            )

            HStack {
                Button("Isolate Red") { model.runKeyDiagnostic(.red) }
                Button("Isolate Green") { model.runKeyDiagnostic(.green) }
                Button("Isolate Blue") { model.runKeyDiagnostic(.blue) }
                Button("Isolate White") { model.runKeyDiagnostic(.white) }
            }
        }
    }

    private func diagnosticButton(_ title: String, _ diagnostic: DiagnosticColor, _ color: Color) -> some View {
        Button(title) { model.runBoardDiagnostic(diagnostic) }
            .tint(color)
    }
}
