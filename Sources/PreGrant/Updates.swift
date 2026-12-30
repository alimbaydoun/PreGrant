#if PREGRANT_UPDATES
import AppKit
import PreGrantCore
import Sparkle

@MainActor
final class Updates: NSObject, ObservableObject, SPUUpdaterDelegate {
    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil)
    @Published private(set) var available = false
    @Published var automatic = false {
        didSet {
            if controller.updater.automaticallyChecksForUpdates != automatic {
                controller.updater.automaticallyChecksForUpdates = automatic
            }
        }
    }
    private var observation: NSKeyValueObservation?

    func start() {
        guard observation == nil else { return }
        controller.startUpdater()
        automatic = controller.updater.automaticallyChecksForUpdates
        observation = controller.updater.observe(\.canCheckForUpdates, options: [.initial, .new]) { [weak self] _, change in
            let ready = change.newValue ?? false
            Task { @MainActor in self?.available = ready }
        }
    }

    func check() { controller.checkForUpdates(nil) }

    func feedURLString(for updater: SPUUpdater) -> String? { UpdateDestination.feed }

    func updater(_ updater: SPUUpdater, shouldProceedWithUpdate item: SUAppcastItem,
                 updateCheck: SPUUpdateCheck) throws {
        guard UpdateDestination.accepts(item.fileURL, version: item.displayVersionString),
              item.infoURL == nil, item.releaseNotesURL == nil, item.fullReleaseNotesURL == nil
        else {
            throw NSError(domain: "PreGrant", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "This update does not match the official PreGrant release location."
            ])
        }
    }

    func updater(_ updater: SPUUpdater, shouldDownloadReleaseNotesForUpdate item: SUAppcastItem) -> Bool {
        false
    }
}
#endif
