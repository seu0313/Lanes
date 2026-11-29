import SwiftUI
import UIKit

@MainActor
struct DemoDefinitionView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var didCopy = false
    let source: String?

    var body: some View {
        NavigationStack {
            Group {
                if let source {
                    ScrollView([.horizontal, .vertical]) {
                        Text(verbatim: source)
                            .font(.system(.footnote, design: .monospaced))
                            .textSelection(.enabled)
                            .padding(16)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                } else {
                    Text("The timeline definition is unavailable.")
                        .foregroundStyle(.secondary)
                        .padding()
                }
            }
            .navigationTitle("Timeline Definition")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                if let source {
                    ToolbarItem(placement: .primaryAction) {
                        Button(didCopy ? "Copied" : "Copy") {
                            UIPasteboard.general.string = source
                            didCopy = true
                        }
                    }
                }
            }
        }
    }
}
