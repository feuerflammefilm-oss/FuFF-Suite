import AppKit
import FuFFCore
import SwiftUI

/// Startbildschirm: Neues Projekt, Projekt öffnen, zuletzt verwendet.
struct StartView: View {
    @EnvironmentObject var suite: Suite
    @EnvironmentObject var projekte: ProjektStore

    var body: some View {
        VStack(spacing: 26) {
            Spacer(minLength: 20)
            VStack(spacing: 8) {
                if let image = NSImage(named: "SuiteLogo") {
                    Image(nsImage: image)
                        .renderingMode(.template)
                        .resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                        .foregroundStyle(.primary)
                        .frame(width: 72, height: 72)
                }
                Text("FuFF Suite").font(.largeTitle.weight(.heavy))
                Text("Ein Projekt ist ein Film. Alles wird einmal erfasst und gilt für alle Listen.")
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 16) {
                StartKnopf(titel: "Neues Projekt …", symbol: "plus.rectangle.on.folder", taste: "⇧⌘N") {
                    projekte.neuesProjektWaehlen()
                    if projekte.ordner != nil { suite.active = .projekt }
                }
                StartKnopf(titel: "Projekt öffnen …", symbol: "folder", taste: "⇧⌘O") {
                    projekte.projektOeffnenWaehlen()
                    if projekte.ordner != nil { suite.active = .projekt }
                }
            }

            if !projekte.zuletzt.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Zuletzt verwendet").font(.headline)
                    ForEach(projekte.zuletzt, id: \.self) { url in
                        Button {
                            projekte.oeffnen(url)
                            if projekte.ordner != nil { suite.active = .projekt }
                        } label: {
                            HStack {
                                Image(systemName: "film")
                                    .foregroundStyle(.secondary)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(url.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "-", with: " "))
                                    Text(url.deletingLastPathComponent().path)
                                        .font(.caption).foregroundStyle(.secondary)
                                        .lineLimit(1).truncationMode(.middle)
                                }
                                Spacer()
                            }
                            .padding(.vertical, 5).padding(.horizontal, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.04)))
                    }
                }
                .frame(maxWidth: 520)
            }

            if !projekte.meldung.isEmpty {
                Text(projekte.meldung).foregroundStyle(.red)
            }

            Spacer(minLength: 20)

            if projekte.ordner == nil {
                Button("Werkzeuge ohne Projekt öffnen") {
                    projekte.ohneProjekt = true
                    if suite.active == .projekt { suite.active = .schnittliste }
                }
                .buttonStyle(.link)
                .help("Übergang: Die Listen arbeiten vorerst noch wie bisher, auch ohne Projekt.")
                .padding(.bottom, 16)
            }
        }
        .padding(30)
    }
}

private struct StartKnopf: View {
    let titel: String
    let symbol: String
    let taste: String
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 30))
                Text(titel).font(.headline)
                Text(taste).font(.caption).foregroundStyle(.secondary)
            }
            .frame(width: 200, height: 130)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.primary.opacity(hover ? 0.09 : 0.05))
            )
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.12)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}
