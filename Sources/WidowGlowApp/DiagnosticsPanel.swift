import SwiftUI
import WidowGlowCore

struct DiagnosticsPanel: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Full-board LED diagnostics")
                    .font(.headline)
                Text("Lights every matrix cell at 100% brightness so dead or weak LEDs stand out.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 6) {
                    diagnosticButton("Red", .red, .red)
                    diagnosticButton("Green", .green, .green)
                    diagnosticButton("Blue", .blue, .blue)
                    diagnosticButton("White", .white, .white)
                    Button {
                        model.runBoardDiagnostic(.off)
                    } label: {
                        Label("Off", systemImage: "circle")
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .glowCard()

            VStack(alignment: .leading, spacing: 8) {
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
                    isolateButton("Red", .red, .red)
                    isolateButton("Green", .green, .green)
                    isolateButton("Blue", .blue, .blue)
                    isolateButton("White", .white, .white)
                }
            }
            .glowCard()
        }
    }

    private func diagnosticButton(_ title: String, _ diagnostic: DiagnosticColor, _ color: Color) -> some View {
        Button {
            model.runBoardDiagnostic(diagnostic)
        } label: {
            HStack(spacing: 4) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(title)
            }
        }
        .tint(color)
        .frame(maxWidth: .infinity)
    }

    private func isolateButton(_ title: String, _ diagnostic: DiagnosticColor, _ color: Color) -> some View {
        Button {
            model.runKeyDiagnostic(diagnostic)
        } label: {
            HStack(spacing: 4) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(title)
            }
        }
        .frame(maxWidth: .infinity)
    }
}
