// Run inside a disposable, older, ad hoc app bundle. No download or installation.
import AppKit
import Sparkle

@MainActor
final class Probe: NSObject, SPUUpdaterDelegate {
    func feedURLString(for updater: SPUUpdater) -> String? { CommandLine.arguments[1] }
    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        guard item.fileURL?.absoluteString == CommandLine.arguments[2] else { exit(2) }
        print("Accepted signed PreGrant update", item.versionString)
        exit(0)
    }
    func updater(_ updater: SPUUpdater, didAbortWithError error: Error) {
        let failure = error as NSError
        let cause = failure.userInfo[NSUnderlyingErrorKey] as? NSError
        guard failure.domain == "SUSparkleErrorDomain", failure.code == 1000,
              cause?.domain == failure.domain, cause?.code == 3002 else {
            print("Unexpected failure", error)
            exit(5)
        }
        print("Rejected altered feed signature")
        exit(3)
    }
}
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let probe = Probe()
let controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: probe, userDriverDelegate: nil)
try controller.updater.start()
controller.updater.checkForUpdateInformation()
DispatchQueue.main.asyncAfter(deadline: .now() + 15) { exit(4) }
app.run()
