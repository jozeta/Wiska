import AppIntents
import Core
import SwiftUI

@main
struct WiskaApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var model: AppModel

    init() {
        let model = AppModel()
        model.start()
        _model = State(initialValue: model)
        AppDelegate.model = model
        AppDependencyManager.shared.add(dependency: model)
    }

    var body: some Scene {
        MenuBarExtra {
            MenuContent(model: model)
                .labelStyle(.titleAndIcon)   // menus show only the title otherwise
        } label: {
            MenuBarLabel(model: model)
        }
        Window(HistoryWindow.title, id: HistoryWindow.id) {
            HistoryView(store: model.history, settings: model.settings)
        }
        Window(TranscribeFileWindow.title, id: TranscribeFileWindow.id) {
            TranscribeFileView(model: model)
        }
        Window(WhatCanISayWindow.title, id: WhatCanISayWindow.id) {
            WhatCanISayView(model: model)
        }
        Window(OnboardingWindow.title, id: OnboardingWindow.id) {
            OnboardingView(model: model)
        }
        .windowResizability(.contentSize)
        Settings {
            SettingsView(model: model)
        }
    }
}

/// Opens `wiska://` links.
final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor static weak var model: AppModel?

    func application(_ application: NSApplication, open urls: [URL]) {
        MainActor.assumeIsolated {
            for url in urls {
                guard let link = WiskaLink(url: url) else {
                    AppModel.logIgnoredLink()
                    continue
                }
                Self.model?.open(link)
            }
        }
    }
}

private struct MenuBarLabel: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Group {
            if model.menuBarSymbol == "waveform" {
                Image("MenuBarIcon")
            } else {
                Image(systemName: model.menuBarSymbol)
            }
        }
        .onAppear {
            if model.takeOnboardingLaunchOffer() { OnboardingWindow.open(openWindow) }
        }
        // initial: a link that launched Wiska may have asked before this view existed.
        .onChange(of: model.windowRequest, initial: true) { _, request in
            guard let request else { return }
            model.windowRequest = nil
            switch request {
            case .transcribe: TranscribeFileWindow.open(openWindow)
            case .whatCanISay: WhatCanISayWindow.open(openWindow)
            case .settings:
                NSApp.activate()
                openSettings()
            }
        }
    }
}
