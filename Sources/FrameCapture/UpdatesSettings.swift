import Sparkle
import SwiftUI

struct CheckForUpdatesButton: View {
    let controller: SPUStandardUpdaterController
    @State private var canCheck = false

    var body: some View {
        Button("Check for Updates…") {
            controller.checkForUpdates(nil)
        }
        .disabled(!canCheck)
        .onReceive(controller.updater.publisher(for: \.canCheckForUpdates)) { canCheck = $0 }
    }
}

struct UpdatesSettings: View {
    let controller: SPUStandardUpdaterController
    @State private var automaticChecks = false
    @State private var automaticUpdates = false
    @State private var allowsAutomaticUpdates = false

    private var installedVersion: String {
        let info = Bundle.main.infoDictionary
        guard let version = info?["CFBundleShortVersionString"] as? String else { return "Unknown" }
        guard let build = info?["CFBundleVersion"] as? String else { return version }
        return "\(version) (build \(build))"
    }

    var body: some View {
        Form {
            Section("Software Updates") {
                LabeledContent("Installed version", value: installedVersion)
                Toggle("Check for updates automatically", isOn: Binding(
                    get: { automaticChecks },
                    set: { controller.updater.automaticallyChecksForUpdates = $0 }
                ))
                Toggle("Download and install updates automatically", isOn: Binding(
                    get: { automaticUpdates },
                    set: { controller.updater.automaticallyDownloadsUpdates = $0 }
                ))
                .disabled(!allowsAutomaticUpdates)
                CheckForUpdatesButton(controller: controller)
            }
        }
        .formStyle(.grouped)
        .onReceive(controller.updater.publisher(for: \.automaticallyChecksForUpdates)) { automaticChecks = $0 }
        .onReceive(controller.updater.publisher(for: \.automaticallyDownloadsUpdates)) { automaticUpdates = $0 }
        .onReceive(controller.updater.publisher(for: \.allowsAutomaticUpdates)) { allowsAutomaticUpdates = $0 }
    }
}
