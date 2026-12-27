import AppKit
import SwiftUI
import AKMListeTool
import DialoglisteTool
import FuFFCore
import InsertlisteTool
import TranscribeTool

/// Einstieg: Kommandozeile für die Selbsttests beim Bauen, sonst die App.
///
///     "FUF Tools" akm --cli …            (wie früher AKMListe --cli …)
///     "FUF Tools" akm --suche "…"
///     "FUF Tools" insertliste --cli …    (wie früher Insertliste --cli …)
///     "FUF Tools" dialogliste --cli …    (wie früher Dialogliste --cli …)
///     "FUF Tools" projekt --selbsttest … (Projektmodell prüfen)
///     "FUF Tools" transkription --bildtimecode <film>  (Timecode im Bild lesen)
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
