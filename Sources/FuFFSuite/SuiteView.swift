import AppKit
import FuFFCore
import TranscribeTool
import SwiftUI

/// Fenster der Suite: links die Werkzeugleiste, rechts das gewählte Werkzeug.
struct SuiteView: View {
    @EnvironmentObject var suite: Suite
    @EnvironmentObject var projekte: ProjektStore

    var body: some View {
        if projekte.ordner == nil && !projekte.ohneProjekt {
            StartView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            HStack(spacing: 0) {
                ToolRail()
                Divider()
                toolView
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .id(suite.active)
            }
            .task(id: Anbindung(daten: projekte.ordner?.daten, werkzeug: suite.active)) { verbindeWerkzeuge() }
            .onChange(of: suite.active) { _ in sichereListen() }
        }
    }

    /// Ändert sich, sobald sich am Projekt etwas ändert, das die Werkzeuge brauchen – oder ein anderes Werkzeug vorne ist
    private struct Anbindung: Equatable {
        var daten: ProjektDaten?
        var werkzeug: Tool
    }

    /// Listen der Werkzeuge in den Projektordner sichern (beim Wechsel des Werkzeugs)
    private func sichereListen() {
        // Umbenannte Personen (Projekt, Transkription, Insertliste): Projekt anpassen, dann übernehmen alle Werkzeuge
        // die neuen Namen. Vor dem Übernehmen neuer Personen, sonst käme der neue Name als weitere Person dazu.
        let ausWerkzeugen = suite.transcribe.namensAenderungen().map { Umbenennung(alt: $0.alt, neu: $0.neu) }
            + suite.insertliste.namensAenderungen()
        let neu = projekte.umbenennungenUebernehmen(ausWerkzeugen: ausWerkzeugen)
        suite.transcribe.umbenennen(neu.map { (alt: $0.alt, neu: $0.neu) })
        // Wer in der Insertliste neu angelegt wurde, steht danach auch in der Personenliste des Projekts
        projekte.protagonistenUebernehmen(suite.insertliste.neuePersonen())
        projekte.protagonistenAusTranskript()
        suite.schnittliste.sichern()
        suite.insertliste.sichern()
        suite.akm.sichern()
        suite.dialogliste.sichern()
    }

    /// Werkzeuge mit dem geöffneten Projekt verbinden: sie nehmen daraus, was sie brauchen.
    /// Nur das Werkzeug vorne lädt – die anderen holen es nach, sobald man zu ihnen wechselt.
    private func verbindeWerkzeuge() {
        guard let o = projekte.ordner else {
            suite.transcribe.verbinde(nil)
            return
        }
        let d = o.daten
        // Zur Auswahl für die Sprecher: alle Personen des Projekts – zuerst Protagonist/innen, dann das Team
        // (auch Regie oder Sprecherin reden im Material)
        let personen = (d.personen.filter { $0.rolle == .protagonist } + d.personen.filter { $0.rolle == .team })
            .map(\.name).filter { !$0.isEmpty }
        let store = projekte
        suite.transcribe.verbinde(TranskriptProjekt(
            pfad: o.url.path, titel: d.titel, film: d.film, personen: personen,
            uebernehmen: { daten, name in store.transkriptUebernehmen(daten, dateiname: name) }))
        switch suite.active {
        case .schnittliste: suite.schnittliste.verbinde(d)
        case .insertliste: suite.insertliste.verbinde(d)
        case .akm: suite.akm.verbinde(d)
        case .dialogliste: suite.dialogliste.verbinde(d)
        case .projekt, .transcribe, .convert: break
        }
    }

    @ViewBuilder private var toolView: some View {
        switch suite.active {
        case .projekt:
            if projekte.ordner != nil { ProjektView() } else { StartView() }
        case .transcribe: suite.transcribe.view
        case .convert: suite.convert.view
        case .schnittliste: suite.schnittliste.view
        case .insertliste: suite.insertliste.view
        case .dialogliste: suite.dialogliste.view
        case .akm: suite.akm.view
        }
    }
}

private struct ToolRail: View {
    @EnvironmentObject var suite: Suite
    @EnvironmentObject var projekte: ProjektStore

    var body: some View {
        VStack(spacing: 6) {
            SuiteLogo()
                .padding(.bottom, 2)
            Text(projekte.ordner == nil ? "ohne Projekt" : projekte.titel)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .help(projekte.ordner?.url.path ?? "Kein Projekt geöffnet")
                .padding(.bottom, 4)
            ForEach(Tool.allCases) { tool in
                ToolButton(tool: tool, selected: suite.active == tool) { suite.active = tool }
            }
            Spacer()
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 6)
        .frame(width: 96)
        .background(.bar)
    }
}

private struct ToolButton: View {
    let tool: Tool
    let selected: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                icon
                    .frame(width: 56, height: 43)
                Text(tool.title)
                    .font(.caption)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(selected ? Color.primary.opacity(0.10) : hover ? Color.primary.opacity(0.05) : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help("\(tool.title) – \(tool.subtitle) (⌃⌘\(String(tool.shortcut.character)))")
    }

    /// Ruhige, einfarbige Piktogramme – der Name steht ja darunter
    private var icon: some View {
        Image(systemName: tool.systemImage)
            .font(.system(size: 20, weight: .regular))
            .foregroundStyle(selected ? Color.primary : Color.secondary)
    }
}

/// Logo oben in der Werkzeugleiste: Spule mit Sechskant-Muttern und „FuFF / TOOLS“ (Archivo, o als Kettenglieder)
private struct SuiteLogo: View {
    private static let bild: NSImage? = {
        guard let url = Bundle.main.url(forResource: "SuiteLogo", withExtension: "png"),
              let img = NSImage(contentsOf: url) else { return nil }
        img.isTemplate = true   // passt sich hellem und dunklem Modus an
        return img
    }()

    var body: some View {
        if let bild = Self.bild {
            Image(nsImage: bild)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: 80)
                .foregroundStyle(.primary)
                .accessibilityLabel("FuFF Tools")
        } else {
            Text("FuFF Tools").font(.callout.weight(.semibold))
        }
    }
}
