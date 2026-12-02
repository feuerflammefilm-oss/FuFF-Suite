import FuFFCore
import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @State private var dropTargeted = false
    @State private var confirmRebuild = false

    var body: some View {
        Group {
            if model.hasTranscript { main } else { start }
        }
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            Self.urls(from: providers) { urls in
                if urls.contains(where: { $0.pathExtension.lowercased() == DialogSession.fileExtension }),
                   !Self.confirmDiscard(model) { return }
                model.open(urls)
            }
            return true
        }
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [8]))
                    .padding(6).allowsHitTesting(false)
            }
        }
        .toolbar {
            ToolbarItemGroup {
                Button { Self.openPanel(model) } label: { Label("Dateien hinzufügen", systemImage: "doc.badge.plus") }
                    .help("Transkript (CSV), EDL, Insertliste (.docx) oder gesicherte Dialogliste öffnen (⌘O)")
                Button { Self.save(model, asNew: false) } label: { Label("Sichern", systemImage: "square.and.arrow.down") }
                    .disabled(!model.hasTranscript)
                    .help("Dialogliste mit allen Eingaben sichern (⌘S)")
                Button { model.showProduktion = true } label: { Label("Produktionsdaten", systemImage: "person.text.rectangle") }
                    .help("Kopfdaten (Titel, Autor, Sprecher/in …) – gemeinsam mit den anderen FuFF-Tools")
                Button { model.showSettings = true } label: { Label("Dateien & Spuren", systemImage: "slider.horizontal.3") }
                    .disabled(!model.hasTranscript)
                    .help("Geladene Dateien, Sprecherspur und Filmbeginn")
                Button { model.showSpeakers = true } label: { Label("Personen zuordnen", systemImage: "person.2") }
                    .disabled(!model.hasTranscript)
                    .help("Welche Stimme aus dem Transkript ist welche Person?")
                Button { confirmRebuild = true } label: { Label("Liste neu berechnen", systemImage: "arrow.clockwise") }
                    .disabled(!model.hasTranscript)
                    .help("Liste frisch aus Transkript, EDL und Insertliste erstellen – eigene Änderungen werden verworfen")
                Button { exportPanel() } label: { Label("Exportieren", systemImage: "square.and.arrow.up") }
                    .disabled(model.blocks.isEmpty)
                    .keyboardShortcut("e", modifiers: .command)
                    .help("Text- und Dialogliste als Word-Datei speichern (⌘E)")
            }
        }
        .navigationTitle(model.windowTitle)
        .sheet(isPresented: $model.showSettings) { SettingsSheet().environmentObject(model) }
        .sheet(isPresented: $model.showSpeakers) { SpeakerSheet().environmentObject(model) }
        .sheet(isPresented: $model.showProduktion) { ProduktionSheet().environmentObject(model) }
        .alert("Liste neu berechnen?", isPresented: $confirmRebuild) {
            Button("Neu berechnen", role: .destructive) { model.rebuild() }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Alle eigenen Änderungen an Blöcken, die Zuordnung der Stimmen und die gewählte OFF-Text-Spur werden verworfen. Die Liste wird frisch aus Transkript, EDL und Insertliste erstellt. Dateien, Produktionsdaten und Filmbeginn bleiben.")
        }
        .alert(model.message ?? "", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
            Button("OK") { model.message = nil }
        }
    }

    // MARK: Start

    private var start: some View {
        VStack(spacing: 18) {
            Image(systemName: "text.bubble").font(.system(size: 56)).foregroundStyle(.secondary)
            Text("Dateien hierher ziehen").font(.title2.weight(.semibold))
            VStack(alignment: .leading, spacing: 6) {
                need("Transkript aus FuFF Transcribe (Tabelle/CSV)", ok: model.session.transkript != nil, pflicht: true)
                need("EDL aus dem Schnitt (für OFF-Text-Spur und Namenseinblendungen)", ok: !model.session.edls.isEmpty)
                need("Insertliste (.docx) – Namen und Funktionen", ok: model.session.insertliste != nil)
                need("Übersetzung aus FuFF Transcribe (CSV), wenn fremdsprachige O-Töne vorkommen", ok: model.session.uebersetzung != nil)
                need("Film – die App liest die Bauchbinden im Bild (lokal, nichts wird hochgeladen)", ok: model.hasFilm)
            }
            Text("Gesicherte Dialoglisten (.fuffdialog) lassen sich ebenso öffnen.").foregroundStyle(.secondary)
            Button("Öffnen …") { Self.openPanel(model) }.controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }

    private func need(_ t: String, ok: Bool, pflicht: Bool = false) -> some View {
        Label(t + (pflicht ? "" : " – optional"), systemImage: ok ? "checkmark.circle.fill" : "circle")
            .foregroundStyle(ok ? Color.green : Color.primary)
    }

    // MARK: Hauptansicht

    private var main: some View {
        VStack(spacing: 0) {
            header
            Divider()
            HSplitView {
                BlockTable().environmentObject(model).frame(minWidth: 420)
                DetailView().environmentObject(model).frame(minWidth: 320, idealWidth: 380)
            }
            Divider()
            statusBar
        }
    }

    private var header: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.session.produktion.sendetitel.isEmpty ? "Produktion ohne Titel" : model.session.produktion.sendetitel)
                    .font(.headline)
                Text([model.session.transkript?.name, model.session.edls.isEmpty ? "keine EDL" : model.session.edls.map(\.name).joined(separator: ", "),
                      model.session.insertliste?.name ?? "keine Insertliste"].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            if model.blocks.allSatisfy({ $0.art == .oton }) {
                Button { model.showSpeakers = true } label: {
                    Label("Welche Stimme spricht den OFF-Text?", systemImage: "exclamationmark.bubble")
                }
                .help("In „Personen zuordnen“ die Stimme des OFF-Texts markieren")
            }
            if let p = model.scanProgress {
                HStack(spacing: 6) {
                    Text("Bauchbinden lesen …").foregroundStyle(.secondary)
                    ProgressView(value: p).frame(width: 100)
                    Button("Abbrechen") { model.cancelScan() }.controlSize(.small)
                }
            } else if model.hasFilm && model.session.einblendungen.isEmpty {
                Button("Bauchbinden lesen") { model.scanFilm() }
                    .help("Liest die Namenseinblendungen im Film und ordnet die Stimmen zu – lokal auf diesem Mac")
            }
            Text("OFF-Text-Spur: \(model.session.sprecherSpuren.isEmpty ? "keine" : model.session.sprecherSpuren.joined(separator: ", "))")
            Button("Ändern …") { model.showSettings = true }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
    }

    private var statusBar: some View {
        HStack {
            Text("\(model.blocks.count) Blöcke")
            Text("· \(model.blocks.filter { $0.art == .sprecher }.count) OFF-Text · \(model.blocks.filter { $0.art == .oton }.count) O-Ton")
                .foregroundStyle(.secondary)
            if model.openCount > 0 { Text("· \(model.openCount) mit offenen Angaben").foregroundStyle(.orange) }
            Spacer()
            if !model.hinweise.isEmpty {
                Text("\(model.hinweise.count) Hinweise").foregroundStyle(.orange)
                    .help(model.hinweise.prefix(20).joined(separator: "\n"))
            }
        }
        .font(.callout).padding(.horizontal, 14).padding(.vertical, 6)
    }

    // MARK: Dateien

    static var projectType: UTType { UTType(filenameExtension: DialogSession.fileExtension) ?? .json }

    static func openPanel(_ model: AppModel) {
        let p = NSOpenPanel()
        p.allowsMultipleSelection = true
        p.allowedContentTypes = [projectType, .commaSeparatedText, .plainText, .json, .data]
        p.message = "Transkript (CSV), EDL, Insertliste (.docx), Produktionsdaten oder gesicherte Dialogliste"
        guard p.runModal() == .OK else { return }
        if p.urls.contains(where: { $0.pathExtension.lowercased() == DialogSession.fileExtension }), !confirmDiscard(model) { return }
        model.open(p.urls)
    }

    static func confirmDiscard(_ model: AppModel) -> Bool {
        guard model.dirty, model.hasTranscript else { return true }
        let a = NSAlert()
        a.messageText = "Änderungen an „\(model.windowTitle.replacingOccurrences(of: " – bearbeitet", with: ""))“ sichern?"
        a.informativeText = "Sonst gehen Eingaben verloren, die noch nicht gesichert sind."
        a.addButton(withTitle: "Sichern")
        a.addButton(withTitle: "Nicht sichern")
        a.addButton(withTitle: "Abbrechen")
        switch a.runModal() {
        case .alertFirstButtonReturn: return save(model, asNew: false)
        case .alertSecondButtonReturn: return true
        default: return false
        }
    }

    static func newList(_ model: AppModel) {
        if confirmDiscard(model) { model.closeAll() }
    }

    @discardableResult
    static func save(_ model: AppModel, asNew: Bool) -> Bool {
        if !asNew, let u = model.projectURL { return model.saveProject(to: u) }
        let p = NSSavePanel()
        p.allowedContentTypes = [projectType]
        let base = model.session.produktion.sendetitel.isEmpty
            ? (model.session.transkript.map { ($0.name as NSString).deletingPathExtension } ?? "Dialogliste")
            : model.session.produktion.sendetitel
        p.nameFieldStringValue = base + "." + DialogSession.fileExtension
        guard p.runModal() == .OK, let u = p.url else { return false }
        return model.saveProject(to: u)
    }

    private func exportPanel() {
        let p = NSSavePanel()
        p.allowedContentTypes = [UTType(filenameExtension: "docx") ?? .data]
        let t = model.session.produktion.sendetitel
        p.nameFieldStringValue = "Text- und Dialogliste\(t.isEmpty ? "" : " " + t).docx"
        guard p.runModal() == .OK, let u = p.url else { return }
        model.export(to: u)
    }

    static func urls(from providers: [NSItemProvider], completion: @escaping ([URL]) -> Void) {
        var result: [URL] = []
        let group = DispatchGroup()
        for p in providers {
            group.enter()
            _ = p.loadObject(ofClass: URL.self) { url, _ in
                DispatchQueue.main.async {
                    if let url { result.append(url) }
                    group.leave()
                }
            }
        }
        group.notify(queue: .main) { completion(result) }
    }
}

// MARK: - Blockliste

struct BlockTable: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Table(model.blocks, selection: $model.selection) {
            TableColumn("Zeit") { b in Text(DialogAnalysis.mmss(b.start)).monospacedDigit() }
                .width(min: 44, ideal: 50, max: 60)
            TableColumn("Art") { b in
                Text(b.art.label).foregroundStyle(b.art == .sprecher ? .primary : .secondary).fontWeight(b.art == .sprecher ? .semibold : .regular)
            }
            .width(min: 54, ideal: 64, max: 74)
            TableColumn("Person") { b in
                Text(b.art == .sprecher ? "" : (b.ohneName ? "(ohne Namen)" : (b.name.isEmpty ? b.speaker : b.name))).lineLimit(1)
                    .foregroundStyle(b.name.isEmpty ? Color.orange : Color.primary)
            }
            .width(min: 90, ideal: 140)
            TableColumn("Text") { b in
                Text((b.fremd ? "[\(b.sprache)] " : "") + b.text).lineLimit(1)
                    .fontWeight(b.art == .sprecher ? .semibold : .regular).italic(b.art == .oton)
            }
            .width(min: 160, ideal: 360)
            TableColumn("Offen") { b in Text(b.offen.joined(separator: ", ")).foregroundStyle(.orange).lineLimit(1) }
                .width(min: 60, ideal: 90)
        }
        .contextMenu(forSelectionType: Block.ID.self) { ids in
            BatchMenu(keys: ids).environmentObject(model)
        }
    }
}

// MARK: - Details

struct DetailView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        if model.selection.count > 1 {
            MultiDetail(keys: model.selection).environmentObject(model)
        } else if let key = model.selection.first, let b = model.block(key) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text(DialogAnalysis.mmss(b.start)).font(.title3.weight(.semibold)).monospacedDigit()
                        Text("bis \(DialogAnalysis.mmss(b.end)) · Stimme „\(b.speaker)“ im Transkript").foregroundStyle(.secondary)
                        Spacer()
                        if model.session.aenderungen[key] != nil {
                            Button("Zurücksetzen") { model.resetBlock(key) }
                                .help("Eigene Änderungen an diesem Block verwerfen")
                        }
                    }
                    Picker("Art", selection: Binding(get: { b.art }, set: { v in model.change(key) { $0.art = v } })) {
                        ForEach(BlockArt.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Text(b.artQuelle).font(.caption).foregroundStyle(.secondary)
                    if b.art == .oton { personBox(key, b) }
                    GroupBox(b.fremd ? "Originalwortlaut (kursiv)" : (b.art == .sprecher ? "OFF-Text (fett)" : "O-Ton (kursiv)")) {
                        TextEditor(text: Binding(get: { b.text }, set: { v in model.change(key) { $0.text = v } }))
                            .font(.body).frame(minHeight: 120)
                    }
                    if b.art == .oton {
                        Toggle("Fremdsprachig – Übersetzung darunter", isOn: Binding(get: { b.fremd }, set: { v in model.change(key) { $0.fremd = v } }))
                        if b.fremd {
                            GroupBox("Übersetzung\(b.sprache.isEmpty ? "" : " (aus \(Locale.current.localizedString(forLanguageCode: b.sprache) ?? b.sprache))")") {
                                VStack(alignment: .leading) {
                                    TextEditor(text: Binding(get: { b.uebersetzung }, set: { v in model.change(key) { $0.uebersetzung = v } }))
                                        .frame(minHeight: 80)
                                    if b.uebersetzung.isEmpty {
                                        Text(model.session.uebersetzung == nil
                                             ? "Keine Übersetzung geladen: in FuFF Transcribe übersetzen und die CSV hierher ziehen."
                                             : "In der geladenen Übersetzung gibt es zu dieser Zeit keinen Text.")
                                            .font(.caption).foregroundStyle(.orange)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(14)
            }
        } else {
            Text("Block in der Liste auswählen").foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func personBox(_ key: String, _ b: Block) -> some View {
        GroupBox("Person (aus der Insertliste)") {
            VStack(alignment: .leading, spacing: 8) {
                Menu(b.name.isEmpty ? "Person wählen …" : b.name) {
                    ForEach(model.personenNamen) { p in
                        Button(p.funktion.isEmpty ? p.name : "\(p.name) – \(p.funktion)") {
                            model.change(key) { $0.name = p.name; $0.funktion = p.funktion }
                        }
                    }
                    Divider()
                    Button("Unbekannt (Stimme aus Transcribe)") { model.change(key) { $0.name = ""; $0.funktion = "" } }
                }
                .fixedSize()
                Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
                    GridRow {
                        Text("Name").foregroundStyle(.secondary)
                        TextField("Name", text: Binding(get: { b.name }, set: { v in model.change(key) { $0.name = v } }))
                            .textFieldStyle(.roundedBorder)
                    }
                    GridRow {
                        Text("Funktion").foregroundStyle(.secondary)
                        TextField("Funktion", text: Binding(get: { b.funktion }, set: { v in model.change(key) { $0.funktion = v } }))
                            .textFieldStyle(.roundedBorder)
                    }
                }
                if !b.nameQuelle.isEmpty {
                    Text("Quelle: \(b.nameQuelle)").font(.caption).foregroundStyle(b.nameQuelle == "Nutzer" ? Color.secondary : Color.orange)
                }
                Text("Gilt nur für diesen Block. Für alle Blöcke derselben Stimme: „Personen zuordnen“.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(4)
        }
    }
}


// MARK: - Mehrere Blöcke gleichzeitig

/// Aktionen für alle ausgewählten Blöcke (Kontextmenü und Mehrfach-Ansicht).
struct BatchMenu: View {
    @EnvironmentObject var model: AppModel
    let keys: Set<String>

    var body: some View {
        Button("Als OFF-Text (fett)") { model.changeAll(keys) { $0.art = .sprecher } }
        Button("Als O-Ton (kursiv)") { model.changeAll(keys) { $0.art = .oton } }
        Divider()
        Menu("Person zuordnen") {
            ForEach(model.personenNamen) { p in
                Button(p.funktion.isEmpty ? p.name : "\(p.name) – \(p.funktion)") {
                    model.changeAll(keys) { $0.art = .oton; $0.name = p.name; $0.funktion = p.funktion }
                }
            }
            Divider()
            Button("Unbekannt (Stimme aus Transcribe)") { model.changeAll(keys) { $0.name = ""; $0.funktion = "" } }
        }
        Button("Fremdsprachig") { model.changeAll(keys) { $0.fremd = true } }
        Button("Nicht fremdsprachig") { model.changeAll(keys) { $0.fremd = false } }
        Divider()
        Button("Eigene Änderungen zurücksetzen") { model.resetAll(keys) }
    }
}

struct MultiDetail: View {
    @EnvironmentObject var model: AppModel
    let keys: Set<String>

    var body: some View {
        let sel = model.blocks.filter { keys.contains($0.key) }
        VStack(alignment: .leading, spacing: 14) {
            Text("\(sel.count) Blöcke ausgewählt").font(.title3.weight(.semibold))
            Text("Stimmen: " + Array(Set(sel.map(\.speaker))).sorted().joined(separator: ", "))
                .foregroundStyle(.secondary)
            GroupBox("Art") {
                HStack {
                    Button("Alle als OFF-Text (fett)") { model.changeAll(keys) { $0.art = .sprecher } }
                    Button("Alle als O-Ton (kursiv)") { model.changeAll(keys) { $0.art = .oton } }
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(4)
            }
            GroupBox("Person für alle ausgewählten Blöcke") {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(model.personenNamen) { p in
                        Button(p.funktion.isEmpty ? p.name : "\(p.name) – \(p.funktion)") {
                            model.changeAll(keys) { $0.art = .oton; $0.name = p.name; $0.funktion = p.funktion }
                        }
                        .buttonStyle(.link)
                    }
                    Button("Unbekannt (Stimme aus Transcribe)") { model.changeAll(keys) { $0.name = ""; $0.funktion = "" } }
                        .buttonStyle(.link)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(4)
            }
            HStack {
                Button("Fremdsprachig") { model.changeAll(keys) { $0.fremd = true } }
                Button("Nicht fremdsprachig") { model.changeAll(keys) { $0.fremd = false } }
                Spacer()
                Button("Eigene Änderungen zurücksetzen") { model.resetAll(keys) }
            }
            Text("Mehrere Blöcke wählen: ⌘-Klick oder ⇧-Klick in der Liste. Rechtsklick zeigt dieselben Aktionen.")
                .font(.caption).foregroundStyle(.secondary)
            Spacer()
        }
        .padding(14)
    }
}
