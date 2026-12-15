import AppKit
import SwiftUI

struct PetPrompt: Equatable {
    enum Style: String, CaseIterable {
        case handDrawn = "Hand-drawn"
        case pixel = "Pixel art"
        case clay = "Soft clay"
        case cartoon = "Cartoon"
    }

    static let descriptionLimit = 500
    var description = ""
    var style = Style.handDrawn
    var usesReference = false

    var text: String? {
        let subject = description.trimmingCharacters(in: .whitespacesAndNewlines)
        guard description.count <= Self.descriptionLimit, usesReference || !subject.isEmpty else { return nil }
        var instructions = ["Draw one animated desktop pet in this style: \(style.rawValue)."]
        if usesReference {
            instructions.append("Use the attached reference image. Preserve the pet’s features, markings and colors.")
        }
        if !subject.isEmpty { instructions.append("Pet description: \(subject)") }
        instructions.append("""
        Deliver a single 1024 × 1792 transparent PNG sprite sheet. Use 4 columns and 7 rows of 256 × 256 square cells.
        Draw four consecutive frames per row, left to right. Order the rows from top to bottom:
        1. Idle: blink and breathe.
        2. Play: hop and land.
        3. Sleep: curl up and breathe slowly.
        4. Running: loop a run in place.
        5. Attention: look up and wave.
        6. Complete: signal that a reply is ready.
        7. Drag: dangle and wiggle.
        Keep the same character, scale and baseline across frames. Keep every pose fully inside its cell with
        transparent padding. Use real alpha transparency. Omit labels, borders, grid lines and checkerboards.
        """)
        return instructions.joined(separator: "\n")
    }
}

struct PetPromptView: View {
    let library: PetLibraryModel
    @Environment(\.dismiss) private var dismiss
    @State private var prompt = PetPrompt()
    @State private var feedback: String?
    @State private var attemptedImport = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Create a pet with AI").font(.title2.bold())
            Text("Bunlet copies text only. Your image generator may charge you.")
                .foregroundStyle(.secondary)
            TextField("Describe your pet", text: $prompt.description,
                      prompt: Text("A sleepy orange cat in a green hoodie"), axis: .vertical)
                .lineLimit(2...4)
                .textFieldStyle(.roundedBorder)
            if prompt.description.count > PetPrompt.descriptionLimit {
                Text("Use \(PetPrompt.descriptionLimit) characters or fewer.")
                    .foregroundStyle(.red)
            }
            Picker("Art style", selection: $prompt.style) {
                ForEach(PetPrompt.Style.allCases, id: \.self) { style in
                    Text(style.rawValue).tag(style)
                }
            }
            Toggle("I’ll attach a reference image in my image generator", isOn: $prompt.usesReference)
            Divider()
            Text(prompt.usesReference
                 ? "Paste the prompt into your image generator and attach your image there. The description is optional."
                 : "Paste the prompt into your image generator to create a sprite sheet.")
            HStack {
                if let feedback { Text(feedback).font(.callout) }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Copy Prompt") {
                    guard let text = prompt.text else { return }
                    NSPasteboard.general.clearContents()
                    feedback = NSPasteboard.general.setString(text, forType: .string)
                        ? "Prompt copied." : "Couldn’t copy the prompt."
                }
                .disabled(prompt.text == nil)
                .keyboardShortcut(.defaultAction)
            }
            Divider()
            HStack {
                Text("Import the generated PNG to use your pet.")
                Spacer()
                if library.busy {
                    ProgressView().controlSize(.small)
                    Button("Cancel", action: library.cancel)
                } else {
                    Button("Import PNG…") {
                        attemptedImport = true
                        library.chooseGeneratedSheet()
                    }
                }
            }
            if attemptedImport, let message = library.message, !library.busy {
                Text(message).font(.callout).textSelection(.enabled)
            }
        }
        .onChange(of: prompt) { feedback = nil }
        .onChange(of: library.selectedID) { dismiss() }
        .padding(24)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }
}
