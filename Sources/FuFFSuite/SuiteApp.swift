import AppKit
import SwiftUI
import AKMListeTool
import ConvertTool
import DialoglisteTool
import InsertlisteTool
import SchnittlisteTool
import TranscribeTool

/// Hält alle Werkzeuge. Jedes Werkzeug behält seinen Stand, wenn man zu einem anderen wechselt.
@MainActor
final class Suite: ObservableObject {
    @Published var active: Tool {
        didSet {
            UserDefaults.standard.set(active.rawValue, forKey: "suite.activeTool")
            updateActive()
        }
    }

    let transcribe = TranscribeModule()
    let convert = ConvertModule()
    let schnittliste = SchnittlisteModule()
    let insertliste = InsertlisteModule()
    let dialogliste = DialoglisteModule()
    let akm = AKMListeModule()

    init() {
        active = UserDefaults.standard.string(forKey: "suite.activeTool").flatMap(Tool.init(rawValue:)) ?? .projekt
        updateActive()
    }

    /// Tastatur-Abkürzungen ohne ⌘ (Pfeiltasten, Leertaste, J K L) gehören nur dem Werkzeug vorne.
    private func updateActive() {
        schnittliste.isActive = active == .schnittliste
        insertliste.isActive = active == .insertliste
    }
}

struct SuiteApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var suite = Suite()
    @StateObject private var projekte = ProjektStore()

    var body: some Scene {
        Window("FuFF Suite", id: "main") {
            SuiteView()
                .environmentObject(suite)
                .environmentObject(projekte)
                .frame(minWidth: 1000, minHeight: 600)
        }
        .defaultSize(width: 1400, height: 820)
        .commands {
            CommandGroup(replacing: .newItem) {
                switch suite.active {
                case .projekt: projektCommands
                case .transcribe: suite.transcribe.fileCommands
                case .convert: suite.convert.fileCommands
                case .schnittliste: suite.schnittliste.newItemCommands
                case .insertliste: suite.insertliste.newItemCommands
                case .dialogliste: suite.dialogliste.newItemCommands
                case .akm: suite.akm.newItemCommands
                }
            }
            CommandGroup(replacing: .saveItem) {
                switch suite.active {
                case .schnittliste: suite.schnittliste.saveItemCommands
                case .insertliste: suite.insertliste.saveItemCommands
                case .dialogliste: suite.dialogliste.saveItemCommands
                case .akm: suite.akm.saveItemCommands
                case .projekt:
                    Button("Projekt sichern") { projekte.jetztSpeichern() }
                        .keyboardShortcut("s")
                        .disabled(projekte.ordner == nil)
                case .transcribe, .convert: EmptyView()
                }
            }
            CommandGroup(after: .newItem) {
                if suite.active != .projekt {
                    Divider()
                    projektCommands
                }
            }
            CommandGroup(before: .sidebar) {
                ForEach(Tool.allCases) { tool in
                    Button(tool.title) { suite.active = tool }
                        .keyboardShortcut(tool.shortcut, modifiers: [.command, .control])
                }
                Divider()
            }
            if suite.active == .schnittliste {
                CommandMenu("Wiedergabe") { suite.schnittliste.playbackMenu }
                CommandMenu("Zeilen") { suite.schnittliste.rowsMenu }
            }
            if suite.active == .insertliste {
                CommandMenu("Insert") { suite.insertliste.insertMenu }
                CommandMenu("Film") { suite.insertliste.filmMenu }
            }
        }
    }

    @ViewBuilder private var projektCommands: some View {
        Button("Neues Projekt …") { projekte.neuesProjektWaehlen(); suite.active = .projekt }
            .keyboardShortcut("n", modifiers: [.command, .shift])
        Button("Projekt öffnen …") { projekte.projektOeffnenWaehlen(); suite.active = .projekt }
            .keyboardShortcut("o", modifiers: [.command, .shift])
        Button("Projekt schließen") { projekte.schliessen() }
            .disabled(projekte.ordner == nil)
    }
}
