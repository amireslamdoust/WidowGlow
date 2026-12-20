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
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 6) {
                diagnosticButton("Red", .red, .red)
                diagnosticButton("Green", .green, .green)
                diagnosticButton("Blue", .blue, .blue)
                diagnosticButton("White", .white, .white)
                Button("Off") { model.runBoardDiagnostic(.off) }
                    .frame(maxWidth: .infinity)
            }

            Divider()

            Text("Single-key isolation")
                .font(.headline)
            Text("Lights one matrix cell so you can check that key's red, green, and blue sub-LEDs.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                TextField("Key name", text: $model.diagnosticKeyName)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 140)
                Toggle("Dim others", isOn: $model.diagnosticDim)
            }

            KeyboardPreviewView(
                matrix: model.preview,
                selected: USQWERTYLayout.key(named: model.diagnosticKeyName),
                onSelect: { key in
                    model.diagnosticKeyName = key.label
                }
            )

            HStack(spacing: 6) {
                Button("Isolate Red") { model.runKeyDiagnostic(.red) }
                    .frame(maxWidth: .infinity)
                Button("Isolate Green") { model.runKeyDiagnostic(.green) }
                    .frame(maxWidth: .infinity)
                Button("Isolate Blue") { model.runKeyDiagnostic(.blue) }
                    .frame(maxWidth: .infinity)
                Button("Isolate White") { model.runKeyDiagnostic(.white) }
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func diagnosticButton(_ title: String, _ diagnostic: DiagnosticColor, _ color: Color) -> some View {
        Button(title) { model.runBoardDiagnostic(diagnostic) }
            .tint(color)
            .frame(maxWidth: .infinity)
    }
}
