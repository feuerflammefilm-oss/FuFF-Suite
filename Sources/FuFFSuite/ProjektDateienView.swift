import AppKit
import AVKit
import FuFFCore
import SwiftUI

/// Film, Fassungen mit EDL, Spurbelegung und Transkript – einmal im Projekt, für alle Listen.
struct ProjektDateienView: View {
    @EnvironmentObject var projekte: ProjektStore
    @Binding var projekt: Projekt
    @State private var neueFassung: NeueFassung?
    @State private var zielHervorgehoben = false

    struct NeueFassung: Identifiable {
        let id = UUID()
        var edls: [URL]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                filmBox
                fassungenBox
                if let f = projekt.aktuelleFassung {
                    GroupBox("Spurbelegung") {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Was liegt auf welcher Spur? Gilt fürs ganze Projekt und wird für neue Fassungen übernommen.")
                                .font(.callout).foregroundStyle(.secondary)
                            SpurbelegungTabelle(projekt: $projekt, fassung: f)
                        }
                        .padding(8)
                    }
                }
                transkriptBox
            }
            .padding(22)
        }
        .sheet(item: $neueFassung) { n in
            FassungSheet(edls: n.edls, vorschlag: namensVorschlag)
                .environmentObject(projekte)
        }
    }

    // MARK: Film

    private var filmBox: some View {
        GroupBox("Film") {
            HStack(spacing: 12) {
                Image(systemName: "film").font(.title2).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    if let pfad = projekt.filmPfad, !pfad.isEmpty {
                        Text(URL(fileURLWithPath: pfad).lastPathComponent)
                        Text(pfad).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        if projekte.ordner?.filmGefunden == false {
                            Label("Nicht gefunden – Festplatte angeschlossen? Sonst neu verknüpfen.", systemImage: "exclamationmark.triangle.fill")
                                .font(.caption).foregroundStyle(.orange)
                        }
                    } else {
                        Text("Noch kein Film verknüpft").foregroundStyle(.secondary)
                        Text("Er wird nur verknüpft, nicht kopiert – Format und Ort sind egal.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button(projekt.filmPfad == nil ? "Film verknüpfen …" : "Anderen Film …") { projekte.filmVerknuepfen() }
            }
            .padding(8)
            if let pfad = projekt.filmPfad, !pfad.isEmpty, projekte.ordner?.filmGefunden == true {
                FilmVorschau(url: URL(fileURLWithPath: pfad))
                    .frame(maxWidth: 640)
                    .frame(height: 300)
                    .padding([.horizontal, .bottom], 8)
            }
        }
    }

    // MARK: Fassungen

    /// Name einer Fassung zum Bearbeiten (erscheint so in Dateinamen und Export-Verlauf)
    private func fassungsName(_ id: UUID) -> Binding<String> {
        Binding(
            get: { projekt.fassungen.first { $0.id == id }?.name ?? "" },
            set: { neu in if let i = projekt.fassungen.firstIndex(where: { $0.id == id }) { projekt.fassungen[i].name = neu } }
        )
    }

    private var fassungenBox: some View {
        GroupBox("Fassungen (EDL)") {
            VStack(alignment: .leading, spacing: 8) {
                if projekt.fassungen.isEmpty {
                    Text("Noch keine EDL. Eine EDL hierher ziehen oder „Fassung hinzufügen“ wählen.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 50)
                } else {
                    ForEach(Array(projekt.fassungen.reversed())) { f in
                        HStack(spacing: 10) {
                            Image(systemName: f.id == projekt.aktuelleFassung?.id ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(f.id == projekt.aktuelleFassung?.id ? Color.accentColor : .secondary)
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 6) {
                                    TextField("Name der Fassung", text: fassungsName(f.id))
                                        .textFieldStyle(.roundedBorder)
                                        .fontWeight(f.id == projekt.aktuelleFassung?.id ? .semibold : .regular)
                                        .frame(maxWidth: 240)
                                        .help("Name der Fassung – hineinklicken und umbenennen, z. B. Abnahme oder Final Cut")
                                    Menu {
                                        ForEach(["Rohschnitt", "Abnahme", "Feinschnitt", "Final Cut", "Sendefassung"], id: \.self) { n in
                                            Button(n) { fassungsName(f.id).wrappedValue = n }
                                        }
                                    } label: { Image(systemName: "pencil") }
                                    .menuStyle(.borderlessButton)
                                    .fixedSize()
                                    .help("Üblichen Namen wählen")
                                }
                                Text(f.edlDateien.map { URL(fileURLWithPath: $0).lastPathComponent }.joined(separator: ", ")
                                     + " · \(f.bildrate) B/s · " + f.angelegt.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if f.id == projekt.aktuelleFassung?.id {
                                Text("aktuell – alle Listen nutzen diese").font(.caption).foregroundStyle(.secondary)
                            } else {
                                Button("Zur aktuellen machen") { projekt.aktuelleFassungID = f.id }
                                    .buttonStyle(.link)
                            }
                        }
                        .padding(.vertical, 3)
                    }
                }
                HStack {
                    Spacer()
                    Button("Fassung hinzufügen …") {
                        let edls = projekte.edlsWaehlen()
                        if !edls.isEmpty { neueFassung = NeueFassung(edls: edls) }
                    }
                }
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 8).stroke(Color.accentColor, lineWidth: zielHervorgehoben ? 2 : 0))
            .dropDestination(for: URL.self) { urls, _ in
                let edls = urls.filter { $0.pathExtension.lowercased() == "edl" }
                guard !edls.isEmpty else { return false }
                neueFassung = NeueFassung(edls: edls)
                return true
            } isTargeted: { zielHervorgehoben = $0 }
        }
    }

    private var namensVorschlag: String {
        switch projekt.fassungen.count {
        case 0: return "Rohschnitt"
        case 1: return "Abnahme"
        case 2: return "Sendefassung"
        default: return "Fassung \(projekt.fassungen.count + 1)"
        }
    }

    // MARK: Transkript

    private var transkriptBox: some View {
        GroupBox("Transkript") {
            HStack(spacing: 12) {
                Image(systemName: "text.quote").font(.title2).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    if let t = projekt.transkriptDatei {
                        Text(URL(fileURLWithPath: t).lastPathComponent)
                        Text("liegt im Projektordner").font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text("Noch kein Transkript").foregroundStyle(.secondary)
                        Text("CSV aus der Transkription (Start; Ende; Sprecher; Text).").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button(projekt.transkriptDatei == nil ? "Transkript wählen …" : "Ersetzen …") { projekte.transkriptWaehlen() }
            }
            .padding(8)
        }
    }
}

// MARK: - Neue Fassung

private struct FassungSheet: View {
    @EnvironmentObject var projekte: ProjektStore
    @Environment(\.dismiss) private var dismiss
    @State var edls: [URL]
    @State private var name: String
    @State private var rate: FrameRate
    @State private var schritt = 1
    @State private var fassung: Fassung?

    init(edls: [URL], vorschlag: String) {
        _edls = State(initialValue: edls)
        _name = State(initialValue: vorschlag)
        _rate = State(initialValue: edls.first.map(EDLParser.suggestedRate) ?? .standard)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if schritt == 1 {
                Text("Neue Fassung").font(.title2.weight(.semibold))
                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 10) {
                    GridRow {
                        Text("Name").foregroundStyle(.secondary)
                        TextField("z. B. Rohschnitt", text: $name).textFieldStyle(.roundedBorder).frame(width: 260)
                    }
                    GridRow {
                        Text("Bildrate").foregroundStyle(.secondary)
                        Picker("", selection: $rate) {
                            ForEach(FrameRate.all) { Text("\($0.label) B/s").tag($0) }
                        }
                        .labelsHidden().frame(width: 140)
                    }
                    GridRow(alignment: .top) {
                        Text("EDL").foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(edls, id: \.self) { Text($0.lastPathComponent) }
                            Button("Weitere EDL …") { edls += projekte.edlsWaehlen() }
                                .buttonStyle(.link)
                                .help("Bei mehreren Bildspuren gibt es meist eine EDL je Spur")
                        }
                    }
                }
                HStack {
                    Spacer()
                    Button("Abbrechen") { dismiss() }.keyboardShortcut(.cancelAction)
                    Button("Weiter: Spurbelegung") {
                        if let f = projekte.fassungHinzufuegen(name: name.isEmpty ? "Fassung" : name, edls: edls, bildrate: rate) {
                            projekte.spurenVorschlagen(f)
                            fassung = f
                            schritt = 2
                        }
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(edls.isEmpty)
                }
            } else if let f = fassung {
                Text("Spurbelegung – \(f.name)").font(.title2.weight(.semibold))
                Text("Für jede belegte Spur wählen, was darauf liegt. Vorschläge kommen aus den Clipnamen – bitte prüfen.")
                    .foregroundStyle(.secondary)
                ScrollView {
                    SpurbelegungTabelle(projekt: projektBinding, fassung: f)
                }
                .frame(minHeight: 200, maxHeight: 420)
                HStack {
                    Spacer()
                    Button("Fertig") { dismiss() }.keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(22)
        .frame(width: 720)
    }

    private var projektBinding: Binding<Projekt> {
        Binding(get: { projekte.ordner?.projekt ?? Projekt() }, set: { projekte.ordner?.projekt = $0 })
    }
}

// MARK: - Spurbelegung

struct SpurbelegungTabelle: View {
    @EnvironmentObject var projekte: ProjektStore
    @Binding var projekt: Projekt
    let fassung: Fassung

    var body: some View {
        let spuren = projekte.belegteSpuren(fassung)
        if spuren.isEmpty {
            Text("In der EDL wurden keine Spuren gefunden. Stimmt das Format (CMX3600)?")
                .foregroundStyle(.secondary)
        } else {
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 7) {
                GridRow {
                    Text("Spur"); Text("Clips"); Text("Beispiele"); Text("Was liegt darauf?")
                }
                .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(spuren) { s in
                    GridRow {
                        Text(s.spur).font(.body.monospaced())
                        Text("\(s.clips)").monospacedDigit().foregroundStyle(.secondary).gridColumnAlignment(.trailing)
                        Text(s.beispiele.joined(separator: ", "))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
                            .frame(maxWidth: 300, alignment: .leading)
                        Picker("", selection: kategorie(s.spur)) {
                            Text("— offen").tag(SpurKategorie?.none)
                            Section("Bild") {
                                ForEach(SpurKategorie.allCases.filter(\.istBild)) { Text($0.titel).tag(SpurKategorie?.some($0)) }
                            }
                            Section("Ton") {
                                ForEach([SpurKategorie.interview, .atmo, .sprecherScratch, .sprecherFinal, .musik]) {
                                    Text($0.titel).tag(SpurKategorie?.some($0))
                                }
                            }
                            Divider()
                            Text(SpurKategorie.sonstiges.titel).tag(SpurKategorie?.some(.sonstiges))
                            Text(SpurKategorie.ignorieren.titel).tag(SpurKategorie?.some(.ignorieren))
                        }
                        .labelsHidden()
                        .frame(width: 190)
                    }
                }
            }
        }
    }

    private func kategorie(_ spur: String) -> Binding<SpurKategorie?> {
        Binding(get: { projekt.spurbelegung[spur] }, set: { projekt.spurbelegung[spur] = $0 })
    }
}

/// Kleine Vorschau des verknüpften Films in der Projektansicht
private struct FilmVorschau: View {
    let url: URL
    @State private var player = AVPlayer()

    var body: some View {
        VideoPlayer(player: player)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .onAppear { laden() }
            .onChange(of: url) { _ in laden() }
            .onDisappear { player.pause() }
    }

    private func laden() {
        if (player.currentItem?.asset as? AVURLAsset)?.url != url {
            player.replaceCurrentItem(with: AVPlayerItem(url: url))
        }
    }
}
