import AppKit
import Core
import SwiftUI

enum WhatCanISayWindow {
    static let id = "what-can-i-say"
    static let title = "What Can I Say?"

    static func open(_ openWindow: OpenWindowAction) {
        NSApp.activate()
        openWindow(id: id)
        DispatchQueue.main.async {
            NSApp.windows.first { $0.title == title }?.orderFrontRegardless()
        }
    }
}

/// Every voice command, spoken mark, list word, snippet and saved command, for one language at
/// a time, searchable. Built from the rules Wiska uses, so it is always current.
struct WhatCanISayView: View {
    let model: AppModel
    @State private var language: Language?
    @State private var query = ""

    var body: some View {
        let languages = model.settings.enabledLanguages
        let shown = language.flatMap { languages.contains($0) ? $0 : nil } ?? startLanguage(languages)
        let sections = CommandCatalog.filter(
            CommandCatalog.sections(for: shown, snippets: model.snippetStore.snippets,
                                    commands: model.commandStore.commands),
            query: query)
        VStack(spacing: 0) {
            if languages.count > 1 {
                Picker("Language", selection: Binding(get: { shown }, set: { language = $0 })) {
                    ForEach(languages, id: \.self) { Text("\($0.flag) \($0.displayName)").tag($0) }
                }
                .pickerStyle(.menu)
                .padding([.horizontal, .top])
            }
            List {
                ForEach(sections) { section in
                    Section(section.title) {
                        ForEach(section.entries, id: \.self) { entry in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.phrases.map { "“\($0)”" }.joined(separator: " · "))
                                Text(entry.meaning).font(.callout).foregroundStyle(.secondary)
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityLabel("\(entry.phrases.joined(separator: ", or ")): \(entry.meaning)")
                        }
                    }
                }
            }
            .overlay {
                if sections.isEmpty { ContentUnavailableView.search(text: query) }
            }
            Text("Say these while dictating. Snippets work anywhere in a dictation; commands follow fn+⌃.")
                .font(.caption).foregroundStyle(.secondary)
                .padding(8)
        }
        .searchable(text: $query, placement: .toolbar, prompt: "Search commands")
        .frame(minWidth: 420, idealWidth: 480, minHeight: 420, idealHeight: 560)
    }

    /// The language heard last, when it's ticked; otherwise the first ticked one.
    private func startLanguage(_ languages: [Language]) -> Language {
        let last = model.settings.lastDetectedLanguage
        return languages.contains(last) ? last : languages.first ?? .english
    }
}
