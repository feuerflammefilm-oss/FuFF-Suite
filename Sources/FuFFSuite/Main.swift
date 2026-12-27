import AppKit
import SwiftUI
import AKMListeTool
import DialoglisteTool
import FuFFCore
import InsertlisteTool
import TranscribeTool

/// Einstieg: Kommandozeile für die Selbsttests beim Bauen, sonst die App.
///
///     "FuFF Suite" akm --cli …            (wie früher AKMListe --cli …)
///     "FuFF Suite" akm --suche "…"
///     "FuFF Suite" insertliste --cli …    (wie früher Insertliste --cli …)
///     "FuFF Suite" dialogliste --cli …    (wie früher Dialogliste --cli …)
///     "FuFF Suite" projekt --selbsttest … (Projektmodell prüfen)
///     "FuFF Suite" transkription --bildtimecode <film>  (Timecode im Bild lesen)
@main
enum Entry {
    static func main() {
        let args = CommandLine.arguments
        if args.count > 1 {
            let rest = [args[0]] + args.dropFirst(2)
            switch args[1] {
            case "akm":
                if AKMListeModule.runCLI(rest) { return }
            case "insertliste":
                if InsertlisteModule.runCLI(rest) { return }
            case "dialogliste":
                if DialoglisteModule.runCLI(rest) { return }
            case "transkription":
                if TranskriptionCLI.run(rest) { return }
            case "projekt":
                if ProjektSelbsttest.runCLI(rest) { return }
            default:
                break
            }
        }
        SuiteApp.main()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
