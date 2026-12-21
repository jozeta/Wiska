import SwiftUI

@main
struct WiskaApp: App {
    @State private var model: AppModel

    init() {
        let model = AppModel()
        model.start()
        _model = State(initialValue: model)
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

private struct MenuBarLabel: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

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
    }
}
