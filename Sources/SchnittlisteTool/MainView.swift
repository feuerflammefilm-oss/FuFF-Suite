import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum TrackColors {
    static func color(_ track: Int) -> Color {
        switch track {
        case 1: return Color(red: 0.20, green: 0.48, blue: 0.95)
        case 2: return Color(red: 0.92, green: 0.45, blue: 0.10)
        case 3: return Color(red: 0.62, green: 0.36, blue: 0.85)
        default: return Color(red: 0.15, green: 0.65, blue: 0.45)
        }
    }
}

struct RowItem: Identifiable {
    var id: UUID { row.id }
    let nr: Int
    let row: Row
}

struct MainView: View {
    @EnvironmentObject var store: ProjectStore
    @State private var showHeader = true

    var body: some View {
        VStack(spacing: 0) {
            if store.project.rows.isEmpty && store.project.filmPath == nil {
                EmptyState()
            } else {
                HeaderForm(expanded: $showHeader)
                Divider()
                VSplitView {
                    if store.project.filmPath != nil {
                        FilmArea()
                            .frame(minHeight: 280, idealHeight: 380)
                    }
                    HSplitView {
                        RowTable()
                            .frame(minWidth: 640)
                        DetailPane()
                            .frame(minWidth: 300, idealWidth: 360, maxWidth: 520)
                    }
                    .frame(minHeight: 200)
                }
                Divider()
                StatusBar()
            }
        }
        .onAppear {
            store.installArrowKeys()
            if store.project.filmPath != nil { showHeader = false }
        }
        .navigationTitle(store.windowTitle)
        .toolbar {
            ToolbarItemGroup {
                Button { store.chooseFilm() } label: { Label("Film laden", systemImage: "play.rectangle") }
                    .help("Fertigen Film zum Mitschauen und Mitschreiben laden (⌘L)")
                Button { store.projektEDLs.isEmpty ? store.chooseEDLs() : store.zeilenAusProjektEDL() } label: {
                    Label(store.projektEDLs.isEmpty ? "EDL laden" : "Zeilen aus EDL", systemImage: "film.stack")
                }
                    .help("EDL laden (eine mit allen Spuren oder je Videospur eine)")
                Button { store.mergeSelection() } label: { Label("Zusammenfassen", systemImage: "arrow.down.right.and.arrow.up.left") }
                    .disabled(store.selection.count < 2)
                    .help("Ausgewählte Zeilen zu einer zusammenfassen (⌘J)")
                Button { store.splitSelection() } label: { Label("Teilen", systemImage: "arrow.up.left.and.arrow.down.right") }
                    .disabled(store.selection.isEmpty)
                    .help("Ausgewählte Zeilen an den EDL-Schnitten wieder teilen (⇧⌘J)")
                Button { store.showSettings = true } label: { Label("Spuren & Regeln", systemImage: "slider.horizontal.3") }
                    .help("Videospuren, Materialarten und Clip-Regeln")
                Button { store.exportExcel() } label: { Label("Excel", systemImage: "tablecells") }
                    .help("Als ORF-Ausschnitt-Erfassung (Excel) exportieren (⌘E)")
            }
        }
        .sheet(isPresented: $store.showSettings) { SettingsView() }
        .sheet(isPresented: Binding(get: { !store.pendingImport.isEmpty },
                                    set: { if !$0 { store.pendingImport = [] } })) { ImportSheet() }
        .alert("Fehler", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("OK") { store.error = nil }
        } message: {
            Text(store.error ?? "")
        }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            Task { @MainActor in
                var urls: [URL] = []
                for p in providers {
                    if let item = try? await p.loadItem(forTypeIdentifier: "public.file-url"),
                       let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                        urls.append(url)
                    }
                }
                let edls = urls.filter { $0.pathExtension.lowercased() == "edl" }
                if let doc = urls.first(where: { $0.pathExtension == ProjectStore.fileExtension }) {
                    store.open(doc)
                    return
                }
                if let prod = urls.first(where: { $0.pathExtension.lowercased() == ProjectStore.productionExtension }) {
                    store.importProduction(prod)
                }
                if let film = urls.first(where: { ProjectStore.videoExtensions.contains($0.pathExtension.lowercased()) }) {
                    store.loadFilm(film)
                }
                if !edls.isEmpty { store.loadEDLs(edls) }
            }
            return true
        }
    }
}

// MARK: - Leerer Zustand

struct EmptyState: View {
    @EnvironmentObject var store: ProjectStore

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "film.stack")
                .font(.system(size: 52))
                .foregroundStyle(.secondary)
            Text("Film und/oder EDL hierher ziehen")
                .font(.title2.weight(.semibold))
            Text("Film: abspielen und bei jedem Szenenwechsel ⏎ drücken – In, Out und Länge setzt die App.\nEDL: macht die Schnitte framegenau und ordnet Quellen zu (V1 Eigendreh · V2 ORF-Archiv · V3 Fremdmaterial).")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            HStack {
                Button("Film laden …") { store.chooseFilm() }
                    .keyboardShortcut(.defaultAction)
                Button("EDL laden …") { store.chooseEDLs() }
                Button("Schnittliste öffnen …") { store.open() }
            }
            if let last = store.lastSession {
                Button {
                    store.restoreLastSession()
                } label: {
                    Label("Letzte Liste fortsetzen: \(last)", systemImage: "clock.arrow.circlepath")
                }
                .buttonStyle(.link)
                .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }
}

// MARK: - Kopfdaten

struct HeaderForm: View {
    @EnvironmentObject var store: ProjectStore
    @Binding var expanded: Bool

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Text("Titel").gridColumnAlignment(.trailing)
                    TextField("Titel der Sendung", text: $store.project.header.titel)
                        .gridCellColumns(3)
                    Text("Datum").gridColumnAlignment(.trailing)
                    DatePicker("", selection: $store.project.header.datum, displayedComponents: .date)
                        .labelsHidden()
                }
                GridRow {
                    Text("Prod.Nummer")
                    TextField("z. B. 19/F4D/034", text: $store.project.header.prodNummer)
                    Text("Material-Nummer").gridColumnAlignment(.trailing)
                    TextField("", text: $store.project.header.materialNummer)
                    Text("Sendedatum")
                    HStack {
                        Toggle("", isOn: Binding(
                            get: { store.project.header.sendedatum != nil },
                            set: { store.project.header.sendedatum = $0 ? (store.project.header.sendedatum ?? Date()) : nil }))
                            .labelsHidden()
                        if store.project.header.sendedatum != nil {
                            DatePicker("", selection: Binding(
                                get: { store.project.header.sendedatum ?? Date() },
                                set: { store.project.header.sendedatum = $0 }), displayedComponents: .date)
                                .labelsHidden()
                        }
                    }
                }
                GridRow {
                    Text("Produktionsart")
                    Picker("", selection: $store.project.header.produktionsart) {
                        ForEach(Header.produktionsarten, id: \.self) { Text($0) }
                    }
                    .labelsHidden()
                    Text("Produzent")
                    TextField("", text: $store.project.header.produzent)
                    Text("Gesamtlänge")
                    HStack(spacing: 6) {
                        TCField(label: "", frames: store.project.totalLength * store.project.fps, fps: store.project.fps,
                                showFrames: false, width: 80) {
                            store.project.header.gesamtlaenge = $0 / store.project.fps
                        }
                        if store.project.header.gesamtlaenge != nil {
                            Button("auto") { store.project.header.gesamtlaenge = nil }
                                .controlSize(.small)
                                .help("Wieder automatisch: \(hms(store.project.autoTotalLength)) (Länge des Films bzw. laut EDL)")
                        }
                    }
                }
                GridRow {
                    Text("Redakteur")
                    TextField("S-Verantwortl. / Redakteur", text: $store.project.header.redakteur)
                    Text("Autor / Gestalter")
                    TextField("", text: $store.project.header.autor)
                    Text("Regisseurin")
                    TextField("", text: $store.project.header.regie)
                }
                GridRow {
                    Text("Für die Richtigkeit")
                    TextField("Für die Richtigkeit des Inhalts", text: $store.project.header.fuerRichtigkeit)
                    Text("Abteilung")
                    TextField("", text: $store.project.header.abteilung)
                    Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                    Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                }
            }
            .padding(.top, 6)
        } label: {
            HStack {
                Text(store.project.header.titel.isEmpty ? "Kopfdaten" : store.project.header.titel)
                    .font(.headline)
                Spacer()
                Button("Produktionsdaten importieren …") { store.chooseProduction() }
                    .controlSize(.small)
                    .help("Kopfdaten aus der AKM-Liste (.fuffprod) übernehmen (⇧⌘P)")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

func hms(_ seconds: Int) -> String {
    String(format: "%02d:%02d:%02d", seconds / 3600, (seconds % 3600) / 60, seconds % 60)
}

// MARK: - Tabelle

struct RowTable: View {
    @EnvironmentObject var store: ProjectStore

    var body: some View {
        let p = store.project
        let items = p.rows.enumerated().map { RowItem(nr: $0.offset + 1, row: $0.element) }
        Table(items, selection: $store.selection) {
            TableColumn("Nr.") { Text("\($0.nr)").monospacedDigit().foregroundStyle(.secondary) }
                .width(34)
            TableColumn("TC IN") { item in
                TCField(label: "", frames: item.row.start - p.recordStart, fps: p.fps, showFrames: false, width: 66, plain: true) {
                    store.project.setStart(item.id, to: $0 + store.project.recordStart)
                }
            }
            .width(72)
            TableColumn("TC OUT") { item in
                // Lückenlos: Out = In der nächsten Zeile. Die letzte Zeile endet mit dem Film.
                HStack(spacing: 2) {
                    TCField(label: "", frames: item.row.end - p.recordStart, fps: p.fps, showFrames: false, width: 66, plain: true) {
                        store.project.setEnd(item.id, to: $0 + store.project.recordStart)
                    }
                    if item.id == p.rows.last?.id, let ende = p.filmEnde, ende != item.row.end {
                        Button { store.project.letzteZeileBisFilmende() } label: { Image(systemName: "arrow.right.to.line") }
                            .buttonStyle(.borderless)
                            .help("Bis zum Ende des Films (\(hms(TC.seconds(ende - p.recordStart, fps: p.fps))))")
                    }
                }
            }
            .width(90)
            TableColumn("Länge") { item in
                Text(hms(p.length(item.row))).monospacedDigit()
            }
                .width(64)
            TableColumn("Motiv / Beschreibung") { item in
                TextField("", text: store.binding(item.id, \.motiv) {
                    store.project.motiv(item.row, transcripts: store.transcripts)
                })
                .textFieldStyle(.plain)
            }
            .width(min: 180, ideal: 300)
            TableColumn("Quelle") { item in
                let c = p.category(of: item.row)
                HStack(spacing: 5) {
                    Circle().fill(TrackColors.color(c.track)).frame(width: 8, height: 8)
                    Text(c.name)
                }
            }
            .width(min: 90, ideal: 110)
            TableColumn("Herkunft / Urheber") { Text(p.herkunft($0.row)) }
                .width(min: 90, ideal: 140)
            TableColumn("Rechteumfang") { Text(p.rechte($0.row)) }
                .width(min: 90, ideal: 130)
        }
        .onDeleteCommand { store.removeSelection() }
        .onChange(of: store.selection) {
            if store.programmaticSelection {
                store.programmaticSelection = false
                return
            }
            if store.selection.count == 1, let id = store.selection.first, let r = store.row(id) {
                store.activeRowID = id
                if store.project.filmPath != nil { store.seek(frame: r.start) }
            }
        }
    }
}

// MARK: - Statuszeile

struct StatusBar: View {
    @EnvironmentObject var store: ProjectStore

    var body: some View {
        let p = store.project
        HStack(spacing: 18) {
            Text("\(p.rows.count) Zeilen · \(p.shots.count) Schnitte")
            ForEach(p.categories) { c in
                let len = p.rows.filter { p.category(of: $0).id == c.id }.reduce(0) { $0 + p.length($1) }
                if len > 0 {
                    HStack(spacing: 5) {
                        Circle().fill(TrackColors.color(c.track)).frame(width: 8, height: 8)
                        Text("\(c.name) \(hms(len))").monospacedDigit()
                    }
                }
            }
            Spacer()
            Text("Gesamtlänge \(hms(p.totalLength))").monospacedDigit()
            if !p.sources.isEmpty {
                Text(p.sources.map(\.name).joined(separator: ", "))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: 260, alignment: .trailing)
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }
}
