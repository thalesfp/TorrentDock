import AppKit
import SwiftUI

struct MagnetLinkSheet: View {
    let onAdd: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var uri = ""

    private var trimmed: String {
        uri.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add Magnet Link")
                .font(.headline)

            TextField("magnet:?xt=urn:btih:…", text: $uri)
                .textFieldStyle(.roundedBorder)

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                Button("Add") {
                    onAdd(trimmed)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!trimmed.hasPrefix("magnet:"))
            }
        }
        .padding()
        .frame(width: 520)
        .onAppear {
            if let pasted = NSPasteboard.general.string(forType: .string), pasted.hasPrefix("magnet:") {
                uri = pasted
            }
        }
    }
}
