import AppIntents

/// "Save to Pluck" in Shortcuts. Pair it with Get Clipboard to save what you
/// copied, then run the shortcut from Back Tap or the Action button.
struct SaveToPluckIntent: AppIntent {
    static let title: LocalizedStringResource = "Save to Pluck"
    static let description = IntentDescription("Saves text to your Pluck history.")

    @Parameter(title: "Text", inputOptions: String.IntentInputOptions(multiline: true))
    var text: String

    static var parameterSummary: some ParameterSummary { Summary("Save \(\.$text) to Pluck") }

    @MainActor
    func perform() async throws -> some IntentResult {
        PhoneStore.shared.add(text: text, source: "Shortcuts")
        return .result()
    }
}

struct PluckShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: SaveToPluckIntent(), phrases: ["Save to \(.applicationName)"],
                    shortTitle: "Save to Pluck", systemImageName: "doc.on.clipboard")
    }
}
