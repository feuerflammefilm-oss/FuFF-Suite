import FuFFCore
import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @State private var dropTargeted = false

    var body: some View {
        HSplitView {
            FilmPane(film: model.film)
                .frame(minWidth: 380, idealWidth: 560)
            ListPane()
                .frame(minWidth: 480, idealWidth: 720)
        }
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            Self.urls(from: providers) { urls in
                if urls.contains(where: { $0.pathExtension.lowercased() == InsertProjekt.fileExtension }),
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
                Button { Self.openPanel(model) } label: { Label("Dateien laden", systemImage: "doc.badge.plus") }
                    .help("Film, EDL, Transkript aus FuFF Transcribe (CSV), Produktionsdaten oder gesicherte Insertliste öffnen (⌘O)")
                Button { Self.save(model, asNew: false) } label: { Label("Sichern", systemImage: "square.and.arrow.down") }
                    .help("Insertliste sichern (⌘S) – die FuFF Dialogliste kann diese Datei direkt öffnen")
                Button { model.showProduktion = true } label: { Label("Produktionsdaten", systemImage: "person.text.rectangle") }
                    .help("Kopfdaten (Titel, Produktionsnummer, Regie …) – gemeinsam mit den anderen FuFF-Tools (⇧⌘P)")
                Button { Self.rueckmeldungPanel(model) } label: { Label("Rückmeldung importieren", systemImage: "arrow.uturn.backward.circle") }
                    .help("Die von der Redaktion bearbeitete Word-Datei wieder einlesen – Änderungen werden übernommen und orange markiert (⇧⌘I)")
                Button { Self.exportPanel(model) } label: { Label("Als Word exportieren", systemImage: "square.and.arrow.up") }
                    .disabled(model.projekt.inserts.isEmpty)
                    .help("Insertliste als Word-Datei für den Sender speichern (⌘E)")
            }
        }
        .navigationTitle(model.windowTitle)
        .onAppear {
            model.installKeyMonitor()
            // Kein Textfeld vorab aktiv – die Pfeiltasten sollen gleich den Film bewegen
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                if !model.focusPending { NSApp.keyWindow?.makeFirstResponder(nil) }
            }
        }
        .sheet(isPresented: $model.showProduktion) { ProduktionSheet().environmentObject(model) }
        .alert("FuFF Insertliste", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
            Button("OK") { model.message = nil }
        } message: {
            Text(model.message ?? "")
        }
    }

    // MARK: Dateien

    static var projectType: UTType { UTType(filenameExtension: InsertProjekt.fileExtension) ?? .json }

    static func openPanel(_ model: AppModel) {
        let p = NSOpenPanel()
        p.allowsMultipleSelection = true
        p.allowedContentTypes = [projectType, .movie, .video, .commaSeparatedText, .plainText, .json, .data]
        p.message = "Film, EDL, Transkript (CSV), Produktionsdaten, gesicherte Insertliste oder Rückmeldung der Redaktion (Word)"
        guard p.runModal() == .OK else { return }
        if p.urls.contains(where: { $0.pathExtension.lowercased() == InsertProjekt.fileExtension }), !confirmDiscard(model) { return }
        model.open(p.urls)
    }

    static func filmPanel(_ model: AppModel) {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.movie, .video, .mpeg4Movie, .quickTimeMovie]
        p.message = "Fertig geschnittenen Film wählen"
        guard p.runModal() == .OK, let u = p.url else { return }
        model.loadFilm(u)
    }

    static func confirmDiscard(_ model: AppModel) -> Bool {
        guard model.dirty, !model.projekt.inserts.isEmpty else { return true }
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
        let t = model.projekt.produktion.sendetitel
        p.nameFieldStringValue = (t.isEmpty ? "Insertliste" : "Insertliste \(t)") + "." + InsertProjekt.fileExtension
        guard p.runModal() == .OK, let u = p.url else { return false }
        return model.saveProject(to: u)
    }

    static func rueckmeldungPanel(_ model: AppModel) {
        let p = NSOpenPanel()
        p.allowedContentTypes = [UTType(filenameExtension: "docx") ?? .data]
        p.message = "Von der Redaktion bearbeitete Insertliste (Word) – Änderungen werden übernommen und markiert"
        guard p.runModal() == .OK, let u = p.url else { return }
        model.open([u])
    }

    static func exportPanel(_ model: AppModel) {
        guard !model.projekt.inserts.isEmpty else { return }
        let p = NSSavePanel()
        p.allowedContentTypes = [UTType(filenameExtension: "docx") ?? .data]
        let t = model.projekt.produktion.sendetitel
        p.nameFieldStringValue = "Insertliste\(t.isEmpty ? "" : " " + t).docx"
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

// MARK: - Film

struct FilmPane: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var film: FilmPlayer
    @State private var startText = ""

    var body: some View {
        VStack(spacing: 10) {
            if film.url != nil {
                PlayerView(player: film.player)
                    .frame(minHeight: 220)
                    .background(Color.black)
            } else {
                filmDrop
            }
            TimecodeBar(film: film)
            Divider()
            HStack {
                ForEach(InsertArt.allCases) { art in
                    if art == .person && !model.projektPersonen.isEmpty {
                        // Person: gleich aus den Protagonist/innen des Projekts wählen
                        Menu {
                            ForEach(model.projektPersonen.indices, id: \.self) { i in
                                let p = model.projektPersonen[i]
                                Button(p.funktion.isEmpty ? p.name : "\(p.name) – \(p.funktion)") { model.neuePerson(p.name, p.funktion) }
                            }
                            Divider()
                            Button("Andere Person …") { model.neu(.person) }
                        } label: {
                            Label(art.neuLabel, systemImage: art.symbol).frame(maxWidth: .infinity)
                        }
                        .help("Neue Person: aus den Protagonist/innen des Projekts wählen oder eine andere eintragen (⌘1)")
                    } else {
                        Button { model.neu(art) } label: {
                            Label(art.neuLabel, systemImage: art.symbol).frame(maxWidth: .infinity)
                        }
                        .help("Neuen Eintrag „\(art.label)“ beginnen (⌘\(InsertArt.allCases.firstIndex(of: art)! + 1)) – ausfüllen, an die Stelle fahren, „Jetzt erstellen“")
                    }
                }
            }
            Text("← → 1 Sekunde · ↑ ↓ 5 Sekunden · J K L (mehrmals = schneller, beim Tippen mit ⌘) · Leertaste spielt ab · Esc beendet das Tippen")
                .font(.caption).foregroundStyle(.secondary)
            Divider()
            filmEinstellungen
        }
        .padding(12)
    }

    private var filmDrop: some View {
        VStack(spacing: 12) {
            Image(systemName: "film").font(.system(size: 44)).foregroundStyle(.secondary)
            Text("Film hierher ziehen").font(.title3.weight(.medium))
            Text("Dann Name und Funktion eintragen, an die Stelle der Bauchbinde fahren und „Jetzt erstellen“ drücken – der Timecode wird übernommen.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary).frame(maxWidth: 360)
            Button("Film laden …") { ContentView.filmPanel(model) }
            if model.projekt.produktion.filmPfad != nil {
                Button("Film aus den Produktionsdaten laden") { model.ladeGemeinsameDateien() }
                    .help(model.projekt.produktion.filmPfad ?? "")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.08)))
    }

    private var filmEinstellungen: some View {
        HStack(spacing: 10) {
            Text("Film-Start-TC").foregroundStyle(.secondary)
            TextField("10:00:00", text: $startText)
                .textFieldStyle(.roundedBorder)
                .font(.body.monospacedDigit())
                .frame(width: 100)
                .onSubmit { if !model.setStartTC(startText) { startText = model.projekt.tcString(model.projekt.startFrames) } }
                .help("Timecode des ersten Filmbildes. Kommt aus der Timecode-Spur des Films oder aus der EDL; Eingabe mit ↩ bestätigen. Einträge bleiben an ihrer Filmstelle.")
            Picker("", selection: Binding(get: { model.projekt.bildrate }, set: { model.projekt.bildrate = $0 })) {
                ForEach(FrameRate.all) { r in Text("\(r.label) fps").tag(r.label) }
            }
            .labelsHidden().frame(width: 110)
            .help("Bildrate (wird aus dem Film gelesen)")
            Spacer()
            if let e = model.projekt.edlPfad {
                Label((e as NSString).lastPathComponent, systemImage: "list.bullet.rectangle")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    .help("EDL: \(e)")
            }
        }
        .onAppear { startText = model.projekt.tcString(model.projekt.startFrames) }
        .onChange(of: model.projekt.filmStartTC) { _ in startText = model.projekt.tcString(model.projekt.startFrames) }
    }
}

/// Transport und großer Timecode – zum Eintippen: Timecode eingeben, ↩, der Film springt hin.
struct TimecodeBar: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var film: FilmPlayer
    @State private var text = ""
    @State private var fehler = false
    @FocusState private var tippt: Bool

    var body: some View {
        let tc = model.projekt.startFrames + Int((film.seconds * model.rate.fps).rounded())
        return HStack(spacing: 6) {
            Button { film.step(seconds: -5) } label: { Image(systemName: "gobackward.5") }
                .help("5 Sekunden zurück (↓)")
            Button { film.step(seconds: -1) } label: { Image(systemName: "backward.fill") }
                .help("1 Sekunde zurück (← oder J)")
            Button { film.togglePlay() } label: { Image(systemName: film.isPlaying ? "pause.fill" : "play.fill").frame(width: 18) }
                .help("Abspielen / Pause (Leertaste oder K)")
            Button { film.step(seconds: 1) } label: { Image(systemName: "forward.fill") }
                .help("1 Sekunde vor (→ oder L)")
            Button { film.step(seconds: 5) } label: { Image(systemName: "goforward.5") }
                .help("5 Sekunden vor (↑)")
            if film.rate != 0 && film.rate != 1 {
                Text(film.rate < 0 ? "◀ \(tempo(-film.rate))" : "▶ \(tempo(film.rate))")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .help("Tempo – J/L mehrmals drücken = schneller, K hält an")
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 0) {
                TextField("hh:mm:ss", text: $text)
                    .textFieldStyle(.plain)
                    .multilineTextAlignment(.trailing)
                    .font(.system(size: 24, weight: .semibold, design: .monospaced))
                    .foregroundStyle(fehler ? Color.red : Color.primary)
                    .frame(width: 150)
                    .focused($tippt)
                    .onSubmit {
                        if model.springe(zuText: text) {
                            fehler = false
                            tippt = false
                            NSApp.keyWindow?.makeFirstResponder(nil)
                        } else {
                            fehler = true
                        }
                    }
                    .help("Timecode eingeben und ↩ – der Film springt hin. Auch „100451“ für 10:04:51 oder die Filmzeit „4:51“.")
                Text(tippt ? "Timecode eingeben, ↩ springt hin" : "Filmzeit \(model.projekt.filmzeit(tc))")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.borderless)
        .onAppear { text = model.projekt.tcString(tc) }
        .onChange(of: tc) { neu in if !tippt { text = model.projekt.tcString(neu) } }
        .onChange(of: tippt) { t in if !t { fehler = false; text = model.projekt.tcString(tc) } }
    }
}

// MARK: - Liste

struct ListPane: View {
    @EnvironmentObject var model: AppModel
    @State private var bereich = 0

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $bereich) {
                Text("Einblendungen").tag(0)
                Text(model.projekt.abspannAenderung.isEmpty ? "Abspann" : "Abspann ●").tag(1)
            }
            .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 320).padding(.vertical, 8)
            if bereich == 1 {
                AbspannView(film: model.film)
            } else {
                einblendungen
            }
            statusZeile
        }
    }

    @ViewBuilder private var einblendungen: some View {
            if model.projekt.inserts.isEmpty {
                leer
            } else {
                tabelle
            }
            Divider()
            if model.selection.count == 1, let id = model.selection.first, let b = model.binding(id) {
                EditorView(eintrag: b)
                    .padding(12)
            } else if model.selection.count > 1 {
                HStack {
                    Text("\(model.selection.count) Einträge markiert").foregroundStyle(.secondary)
                    Button("Neuer Eintrag") { model.selection = [] }
                }
                .frame(maxWidth: .infinity, minHeight: 60)
            } else {
                NeuerEintragView(film: model.film)
                    .padding(12)
            }
    }

    private var leer: some View {
        VStack(spacing: 10) {
            Image(systemName: "text.below.photo").font(.system(size: 40)).foregroundStyle(.secondary)
            Text("Noch keine Einblendungen").font(.title3.weight(.medium))
            Text("Unten eintragen, im Film an die Stelle fahren, „Jetzt erstellen“.\n\nTipp: Ein Transkript aus FuFF Transcribe (CSV) mit benannten Sprechern hineinziehen – die Personen werden übernommen.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary).frame(maxWidth: 420)
            if model.canResume && !model.dirty {
                Button("Letzte Insertliste fortsetzen") { model.resume() }
                    .help("Die zuletzt bearbeitete Liste wiederherstellen")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var tabelle: some View {
        ScrollViewReader { proxy in
            Table(model.liste, selection: $model.selection) {
                TableColumn("Timecode") { e in
                    HStack(spacing: 4) {
                        Text(e.tc == nil ? "–" : model.projekt.tcString(e.tc))
                            .font(.body.monospacedDigit())
                            .foregroundStyle(e.tc == nil ? .secondary : .primary)
                        if !e.aenderung.isEmpty {
                            Image(systemName: "exclamationmark.bubble.fill").foregroundStyle(.orange)
                                .help(e.aenderung)
                        }
                    }
                    .id(e.id)
                }
                .width(min: 85, ideal: 100, max: 120)
                TableColumn("Art") { e in
                    Label(e.art.label, systemImage: e.art.symbol)
                }
                .width(min: 60, ideal: 80, max: 100)
                TableColumn("Name / Titel / Ort") { e in
                    Text(e.zeile1.isEmpty ? "(leer)" : e.zeile1)
                        .fontWeight(e.art == .person ? .semibold : .regular)
                        .foregroundStyle(e.zeile1.isEmpty ? .secondary : .primary)
                }
                .width(min: 120, ideal: 200)
                TableColumn("Funktion / Zusatz") { e in Text(e.zeile2) }
                    .width(min: 100, ideal: 200)
                TableColumn("Bemerkung") { e in Text(e.bemerkung).italic().foregroundStyle(.secondary) }
                    .width(min: 60, ideal: 120)
            }
            .contextMenu(forSelectionType: Insert.ID.self) { ids in
                Button("Timecode auf aktuelle Filmstelle setzen") { model.selection = ids; model.tcUebernehmen() }
                    .disabled(!model.hasFilm)
                Button("Timecodes verschieben …") { model.selection = ids; model.verschiebenFragen() }
                Button("Duplizieren") { model.selection = ids; model.duplizieren() }
                Divider()
                Button("Löschen") { model.selection = ids; model.loeschen() }
            } primaryAction: { ids in
                if let id = ids.first { model.springe(zu: id); model.focusRequest += 1 }
            }
            .onDeleteCommand { model.loeschen() }
            .onChange(of: model.selection) { sel in
                if sel.count == 1, let id = sel.first { model.springe(zu: id) }
            }
            .onChange(of: model.zuletztErstellt) { id in
                if let id { withAnimation { proxy.scrollTo(id) } }
            }
        }
    }

    private var statusZeile: some View {
        let l = model.projekt.inserts
        let n = { (a: InsertArt) in l.filter { $0.art == a }.count }
        let ohneTC = l.filter { $0.tc == nil }.count
        return HStack {
            Text("\(n(.person)) Personen · \(n(.titel)) Titel · \(n(.ort)) Orte · \(n(.credit)) Credits")
            if ohneTC > 0 { Text("· \(ohneTC) ohne Timecode").foregroundStyle(.orange) }
            if model.offeneAenderungen > 0 {
                Text("· \(model.offeneAenderungen) Änderungen der Redaktion offen").foregroundStyle(.orange)
                Button("Alle erledigt") { model.alleErledigt() }.buttonStyle(.link)
            }
            Spacer()
            if !model.projekt.produktion.sendetitel.isEmpty {
                Text(model.projekt.produktion.sendetitel).foregroundStyle(.secondary).lineLimit(1)
            } else {
                Button("Produktionsdaten eingeben …") { model.showProduktion = true }.buttonStyle(.link)
            }
        }
        .font(.callout)
        .padding(.horizontal, 12).padding(.vertical, 6)
    }
}

// MARK: - Neuer Eintrag (noch nicht in der Liste)

struct NeuerEintragView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var film: FilmPlayer
    @FocusState private var focus: Feld?
    @State private var tcText = ""
    @State private var tcFehler = false

    enum Feld: Hashable { case zeile1, zeile2, bemerkung, tc }

    var body: some View {
        let tc: Int? = model.hasFilm ? model.projekt.startFrames + Int((film.seconds * model.rate.fps).rounded()) : model.entwurfTC
        return VStack(alignment: .leading, spacing: 8) {
            Text("Neuer Eintrag").font(.headline)
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow {
                    Text("Art").foregroundStyle(.secondary).gridColumnAlignment(.trailing)
                    Picker("", selection: $model.entwurf.art) {
                        ForEach(InsertArt.allCases) { a in Label(a.label, systemImage: a.symbol).tag(a) }
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 320)
                }
                GridRow {
                    Text(model.entwurf.art.feld1).foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 4) {
                            TextField(model.entwurf.art == .person ? "Vorname Nachname" : model.entwurf.art.feld1, text: $model.entwurf.zeile1)
                                .textFieldStyle(.roundedBorder).focused($focus, equals: .zeile1)
                                .onSubmit { focus = .zeile2 }
                            if model.entwurf.art == .person {
                                PersonenMenue(personen: model.projektPersonen) { p in
                                    model.entwurf.zeile1 = p.name
                                    if !p.funktion.isEmpty { model.entwurf.zeile2 = p.funktion }
                                }
                            }
                        }
                        if model.entwurf.art == .person {
                            PersonenVorschlag(text: model.entwurf.zeile1, personen: model.projektPersonen) { p in
                                model.entwurf.zeile1 = p.name
                                if !p.funktion.isEmpty { model.entwurf.zeile2 = p.funktion }
                                focus = .zeile2
                            }
                        }
                    }
                }
                GridRow {
                    Text(model.entwurf.art.feld2).foregroundStyle(.secondary)
                    TextField(model.entwurf.art == .person ? "z. B. Verhaltensbiologin, Clever Pig Lab" : "optional",
                              text: $model.entwurf.zeile2)
                        .textFieldStyle(.roundedBorder).focused($focus, equals: .zeile2)
                        .onSubmit { model.erstellen() }
                }
                GridRow {
                    Text("Bemerkung").foregroundStyle(.secondary)
                    TextField("optional, z. B. Schreibweise bitte prüfen", text: $model.entwurf.bemerkung)
                        .textFieldStyle(.roundedBorder).focused($focus, equals: .bemerkung)
                        .onSubmit { model.erstellen() }
                }
                GridRow {
                    Text("Timecode").foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        TextField("hh:mm:ss", text: $tcText)
                            .textFieldStyle(.roundedBorder).font(.body.monospacedDigit()).frame(width: 100)
                            .focused($focus, equals: .tc)
                            .foregroundStyle(tcFehler ? Color.red : Color.primary)
                            .onSubmit {
                                tcFehler = !model.springe(zuText: tcText)
                                if !tcFehler { focus = .zeile1 }
                            }
                            .help("Wird von der Filmstelle übernommen. Von Hand eingeben und ↩ – der Film springt hin.")
                        Text(model.hasFilm ? "= aktuelle Filmstelle" : "kein Film geladen – Timecode von Hand")
                            .font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button { model.erstellen() } label: {
                            Label("Jetzt erstellen", systemImage: "plus.circle.fill")
                        }
                        .keyboardShortcut(.return, modifiers: .command)
                        .buttonStyle(.borderedProminent)
                        .disabled(!model.kannErstellen)
                        .help("Eintrag mit diesem Timecode in die Liste übernehmen (↩ im Feld Funktion oder ⌘↩)")
                    }
                }
            }
        }
        .onAppear {
            tcText = model.projekt.tcString(tc)
            if model.focusPending {
                model.focusPending = false
                DispatchQueue.main.async { focus = .zeile1 }
            }
        }
        .onChange(of: tc) { neu in if focus != .tc { tcText = model.projekt.tcString(neu) } }
        .onChange(of: focus) { f in if f != .tc { tcFehler = false; tcText = model.projekt.tcString(tc) } }
        .onChange(of: model.focusRequest) { _ in model.focusPending = false; focus = .zeile1 }
    }
}

// MARK: - Editor für einen Eintrag der Liste

struct EditorView: View {
    @EnvironmentObject var model: AppModel
    @Binding var eintrag: Insert
    @FocusState private var focus: Feld?
    @State private var tcText = ""
    @State private var tcFehler = false

    enum Feld: Hashable { case zeile1, zeile2, bemerkung, tc }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Eintrag bearbeiten").font(.headline)
                Spacer()
                Button("Neuer Eintrag") { model.selection = [] }
                    .help("Markierung aufheben und einen neuen Eintrag beginnen (⌘1 / ⌘2 / ⌘3)")
            }
            if !eintrag.aenderung.isEmpty {
                HStack(alignment: .top) {
                    Image(systemName: "exclamationmark.bubble.fill").foregroundStyle(.orange)
                    Text(eintrag.aenderung).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    Button("Erledigt") { eintrag.aenderung = "" }
                        .help("Änderung der Redaktion geprüft – Markierung entfernen")
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.orange.opacity(0.12)))
            }
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow {
                    Text("Art").foregroundStyle(.secondary).gridColumnAlignment(.trailing)
                    Picker("", selection: $eintrag.art) {
                        ForEach(InsertArt.allCases) { a in Label(a.label, systemImage: a.symbol).tag(a) }
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 320)
                }
                GridRow {
                    Text(eintrag.art.feld1).foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 4) {
                            TextField(eintrag.art == .person ? "Vorname Nachname" : eintrag.art.feld1, text: $eintrag.zeile1)
                                .textFieldStyle(.roundedBorder).focused($focus, equals: .zeile1)
                                .onSubmit { focus = .zeile2 }
                            if eintrag.art == .person {
                                PersonenMenue(personen: model.projektPersonen) { p in
                                    eintrag.zeile1 = p.name
                                    if !p.funktion.isEmpty { eintrag.zeile2 = p.funktion }
                                }
                            }
                        }
                        if eintrag.art == .person {
                            PersonenVorschlag(text: eintrag.zeile1, personen: model.projektPersonen) { p in
                                eintrag.zeile1 = p.name
                                if !p.funktion.isEmpty { eintrag.zeile2 = p.funktion }
                                focus = .zeile2
                            }
                        }
                    }
                }
                GridRow {
                    Text(eintrag.art.feld2).foregroundStyle(.secondary)
                    TextField(eintrag.art == .person ? "z. B. Verhaltensbiologin, Clever Pig Lab" : "optional",
                              text: $eintrag.zeile2)
                        .textFieldStyle(.roundedBorder).focused($focus, equals: .zeile2)
                }
                GridRow {
                    Text("Timecode").foregroundStyle(.secondary)
                    HStack {
                        TextField("hh:mm:ss", text: $tcText)
                            .textFieldStyle(.roundedBorder).font(.body.monospacedDigit()).frame(width: 100)
                            .focused($focus, equals: .tc)
                            .onSubmit { tcSetzen() }
                            .foregroundStyle(tcFehler ? Color.red : Color.primary)
                            .help("Timecode ändern und ↩ – der Film springt an die neue Stelle")
                        Button("Auf Filmstelle setzen") { model.tcUebernehmen() }
                            .disabled(!model.hasFilm)
                            .help("Timecode auf die aktuelle Filmposition setzen (⌘T)")
                        Button("Hinspringen") { model.springe(zu: eintrag.id) }
                            .disabled(!model.hasFilm || eintrag.tc == nil)
                        Text(eintrag.tc.map { "Filmzeit \(model.projekt.filmzeit($0))" } ?? "")
                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
                GridRow {
                    Text("Bemerkung").foregroundStyle(.secondary)
                    TextField("z. B. Schreibweise bitte prüfen", text: $eintrag.bemerkung)
                        .textFieldStyle(.roundedBorder).focused($focus, equals: .bemerkung)
                }
            }
        }
        .onAppear { tcText = model.projekt.tcString(eintrag.tc) }
        .onChange(of: eintrag.id) { _ in tcText = model.projekt.tcString(eintrag.tc); tcFehler = false }
        .onChange(of: eintrag.tc) { tc in if focus != .tc { tcText = model.projekt.tcString(tc) } }
        .onChange(of: model.focusRequest) { _ in model.focusPending = false; focus = .zeile1 }
        .onChange(of: focus) { f in if f != .tc && tcText != model.projekt.tcString(eintrag.tc) { tcSetzen() } }
    }

    private func tcSetzen() {
        let t = tcText.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { eintrag.tc = nil; tcFehler = false; return }
        if let f = model.projekt.parseTC(t) {
            eintrag.tc = f
            tcText = model.projekt.tcString(f)
            tcFehler = false
            model.springe(zu: eintrag.id)
        } else {
            tcFehler = true
        }
    }
}

// MARK: - Abspann

/// Abspann: ein Textfeld, je Zeile „Funktion: Name, Name“, und der Timecode, ab dem er läuft.
struct AbspannView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var film: FilmPlayer
    @State private var tcText = ""
    @State private var tcFehler = false
    @FocusState private var tcFokus: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text("Abspann ab").foregroundStyle(.secondary)
                TextField("hh:mm:ss", text: $tcText)
                    .textFieldStyle(.roundedBorder).font(.body.monospacedDigit()).frame(width: 100)
                    .focused($tcFokus)
                    .foregroundStyle(tcFehler ? Color.red : Color.primary)
                    .onSubmit { setzen() }
                    .help("Ab diesem Timecode läuft der Abspann. ↩ – der Film springt hin.")
                Button("Auf Filmstelle setzen") { model.abspannTCSetzen() }
                    .disabled(!model.hasFilm)
                Button("Hinspringen") { if let t = model.projekt.abspannTC { film.seek(seconds: model.sekunden(t)) } }
                    .disabled(!model.hasFilm || model.projekt.abspannTC == nil)
                Spacer()
            }
            if !model.projekt.abspannAenderung.isEmpty {
                HStack(alignment: .top) {
                    Image(systemName: "exclamationmark.bubble.fill").foregroundStyle(.orange)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Die Redaktion hat den Abspann geändert.").fontWeight(.semibold)
                        Text(model.projekt.abspannAenderung).font(.callout).textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Erledigt") { model.projekt.abspannAenderung = "" }
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.orange.opacity(0.12)))
            }
            Text("Je Zeile eine Funktion: „Kamera: Name, Name“ · „Ton: Name“ · „Mischung: Name“ · „Redaktion ORF: Name, Name“")
                .font(.caption).foregroundStyle(.secondary)
            TextEditor(text: $model.projekt.abspann)
                .font(.body)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.secondary.opacity(0.3)))
        }
        .padding(12)
        .onAppear { tcText = model.projekt.tcString(model.projekt.abspannTC) }
        .onChange(of: model.projekt.abspannTC) { t in if !tcFokus { tcText = model.projekt.tcString(t) } }
        .onChange(of: tcFokus) { f in if !f && tcText != model.projekt.tcString(model.projekt.abspannTC) { setzen() } }
    }

    private func setzen() {
        let t = tcText.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { model.projekt.abspannTC = nil; tcFehler = false; return }
        guard let f = model.projekt.parseTC(t) else { tcFehler = true; return }
        tcFehler = false
        model.projekt.abspannTC = f
        tcText = model.projekt.tcString(f)
        if model.hasFilm { film.seek(seconds: model.sekunden(f)) }
    }
}

/// 2 → „2×“, 1.5 → „1,5×“
func tempo(_ r: Float) -> String {
    r == r.rounded() ? "\(Int(r))×" : String(format: "%.1f×", r).replacingOccurrences(of: ".", with: ",")
}
