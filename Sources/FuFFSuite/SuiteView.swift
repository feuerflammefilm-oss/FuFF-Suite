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
        // Wer in der Insertliste neu angelegt wurde, steht danach auch in der Personenliste des Projekts
        projekte.protagonistenUebernehmen(suite.insertliste.neuePersonen())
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
        // Protagonist/innen zuerst – sie sprechen im Film am häufigsten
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
                    .fill(selected ? tool.farbe.opacity(0.22) : hover ? Color.primary.opacity(0.07) : .clear)
            )
            .overlay(alignment: .leading) {
                if selected {
                    RoundedRectangle(cornerRadius: 2).fill(tool.farbe).frame(width: 3).padding(.vertical, 8)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help("\(tool.title) – \(tool.subtitle) (⌃⌘\(String(tool.shortcut.character)))")
    }

    @ViewBuilder private var icon: some View {
        if let image = NSImage(named: tool.iconName) {
            Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
        } else {
            Image(systemName: tool.systemImage)
                .font(.system(size: 24))
                .foregroundStyle(selected ? Color.accentColor : .secondary)
        }
    }
}

/// Logo der Suite oben in der Werkzeugleiste (Filmrolle mit Flamme)
private struct SuiteLogo: View {
    var body: some View {
        VStack(spacing: 2) {
            if let image = NSImage(named: "SuiteLogo") {
                Image(nsImage: image)
                    .renderingMode(.template)
                    .resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                    .foregroundStyle(.primary)
                    .frame(width: 38, height: 38)
            }
            Text("FuFF Suite").font(.caption.weight(.heavy))
            RoundedRectangle(cornerRadius: 1.5)
                .fill(Color(red: 0.96, green: 0.72, blue: 0.0))
                .frame(width: 44, height: 3)
        }
    }
}
