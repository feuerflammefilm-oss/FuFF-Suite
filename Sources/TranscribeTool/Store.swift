import AppKit
import Foundation
import SwiftUI

enum JobState: Equatable {
    /// geladen, Einstellungen werden noch gewählt – startet erst mit "Los"
    case ready
    case waiting, running, failed(String)
}

@MainActor
final class Job: ObservableObject, Identifiable {
    let id = UUID()
    /// Erste Datei – bei mehreren Teilen einer Aufnahme alle in `teile`
    let url: URL
    let teile: [URL]
    /// Projektordner, in den das fertige Transkript gehört (nil = nur in FuFF Transcribe)
    var fuerProjekt: String?
    var options: JobOptions
    /// Transkript, das nach erfolgreicher Neu-Transkription ersetzt wird
    var replaces: UUID?
    let cancelFlag = CancelFlag()
    @Published var state: JobState = .waiting
    @Published var phase = "Wartet"
    /// 0…1, oder -1 wenn die Dauer der Phase unbekannt ist
    @Published var progress = 0.0
    @Published var preview = ""
    /// Seit wann die aktuelle Phase läuft (für „läuft seit …“)
    @Published var phaseSeit = Date()

    init(urls: [URL], options: JobOptions) {
        self.url = urls[0]
        self.teile = urls
        self.options = options
    }

    convenience init(url: URL, options: JobOptions) { self.init(urls: [url], options: options) }

    /// „Interview.wav“ bzw. „Interview_001.wav + 3 Teile“
    var anzeigeName: String {
        teile.count > 1 ? "\(url.lastPathComponent) + \(teile.count - 1) Teil\(teile.count > 2 ? "e" : "")" : url.lastPathComponent
    }
}

@MainActor
final class Store: ObservableObject {
    @Published var transcripts: [Transcript] = []
    @Published var jobs: [Job] = []
    @Published var selectedID: UUID?
    /// Transkript, für das gerade das Fenster "Zurücksetzen" offen ist
    @Published var resetID: UUID?
    /// Das geöffnete Projekt der Suite (nil = FuFF Transcribe arbeitet für sich)
    @Published var projekt: TranskriptProjekt? {
        didSet {
            if oldValue?.pfad != projekt?.pfad { projektGewechselt() }
            filmTranskriptZuordnen()
        }
    }
    /// Ältere Transkripte ohne Projekt (aus der Zeit vor den Projekten) – nur sichtbar, solange ein Projekt offen ist
    @Published private(set) var aeltere: [Transcript] = []

    /// Transkripte gehören zum Projekt: sie liegen im Projektordner unter Transkript/. Ein neues Projekt
    /// beginnt mit einer leeren Liste. Ältere Transkripte, die schon als Film-Transkript diesem Projekt
    /// zugeordnet waren, ziehen einmalig mit in den Projektordner.
    private func projektGewechselt() {
        if let p = projekt {
            let fm = FileManager.default
            for t in Self.lies(Self.globalerOrdner) where t.projekt.map({ Self.gleich($0, p.pfad) }) == true {
                try? fm.moveItem(at: Self.globalerOrdner.appendingPathComponent("\(t.id.uuidString).json"),
                                 to: folder.appendingPathComponent("\(t.id.uuidString).json"))
            }
        }
        load()
        namenStand = Dictionary(transcripts.map { ($0.id, $0.speakerNames) }, uniquingKeysWith: { a, _ in a })
        // Film-Transkript neu ins Projekt schreiben (Zeiten ab 00:00:00, auch wenn es früher anders geschrieben wurde)
        for t in transcripts where gehoertZumProjekt(t) { insProjekt(t) }
        if let id = selectedID, transcript(id) == nil, !jobs.contains(where: { $0.id == id }) { selectedID = nil }
    }

    /// Gibt es schon ein Transkript genau des Projektfilms, wird es das Film-Transkript des Projekts
    /// (das neueste, falls mehrere) – sofern das Projekt noch keines hat. Ein älteres zieht dabei ins Projekt.
    private func filmTranskriptZuordnen() {
        guard let p = projekt, let film = p.film, !transcripts.contains(where: { gehoertZumProjekt($0) }) else { return }
        let pfad = film.standardizedFileURL.path
        let istFilm = { (t: Transcript) in URL(fileURLWithPath: t.sourcePath).standardizedFileURL.path == pfad }
        if let t = transcripts.first(where: istFilm) {
            insProjektUebernehmen(t.id)
        } else if let t = aeltere.first(where: istFilm) {
            insProjektHolen(t.id)
            insProjektUebernehmen(t.id)
        }
    }

    static func gleich(_ a: String, _ b: String) -> Bool {
        URL(fileURLWithPath: a).standardizedFileURL == URL(fileURLWithPath: b).standardizedFileURL
    }

    /// Die Einstellungen werden in der Seitenleiste per @AppStorage gesetzt.
    private var currentOptions: JobOptions {
        let d = UserDefaults.standard
        return JobOptions(
            language: d.string(forKey: "language") ?? "",
            speakers: d.object(forKey: "speakers") as? Int ?? 0,
            quality: Quality(rawValue: d.string(forKey: "quality") ?? "") ?? .best
        )
    }

    private let engine = TranscriptionEngine()
    private var isProcessing = false
    private var saveTasks: [UUID: Task<Void, Never>] = [:]
    private var runningTasks: [UUID: Task<Transcript, Error>] = [:]

    static let mediaExtensions: Set<String> = [
        "wav", "aif", "aiff", "mp3", "m4a", "aac", "flac", "ogg", "opus", "caf", "wma",
        "mov", "mp4", "m4v", "mkv", "avi", "mxf", "webm", "mts", "m2ts", "mpg", "mpeg", "3gp",
    ]

    /// Ablage ohne Projekt (wie bisher bei FuFF Transcribe)
    static var globalerOrdner: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Transcribe Anything/Transcripts", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Ablage der Transkripte: im Projektordner unter Transkript/, ohne Projekt die bisherige Ablage
    private var folder: URL {
        guard let p = projekt else { return Self.globalerOrdner }
        let dir = URL(fileURLWithPath: p.pfad).appendingPathComponent("Transkript", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    init() { load() }

    // MARK: - Speichern / Laden

    static func lies(_ ordner: URL) -> [Transcript] {
        let files = (try? FileManager.default.contentsOfDirectory(at: ordner, includingPropertiesForKeys: nil)) ?? []
        let decoder = JSONDecoder()
        return files
            .filter { $0.pathExtension == "json" }
            .compactMap { try? decoder.decode(Transcript.self, from: Data(contentsOf: $0)) }
            .sorted { $0.createdAt > $1.createdAt }
    }

    private func load() {
        transcripts = Self.lies(folder).map { t -> Transcript in var t = t; t.splitAtPauses(); return t }
        aeltere = projekt == nil ? [] : Self.lies(Self.globalerOrdner)
    }

    /// Ein älteres Transkript (ohne Projekt) in den Ordner des geöffneten Projekts holen
    func insProjektHolen(_ id: UUID) {
        guard projekt != nil, let t = aeltere.first(where: { $0.id == id }) else { return }
        let von = Self.globalerOrdner.appendingPathComponent("\(id.uuidString).json")
        let nach = folder.appendingPathComponent("\(id.uuidString).json")
        try? FileManager.default.moveItem(at: von, to: nach)
        aeltere.removeAll { $0.id == id }
        var neu = t
        neu.splitAtPauses()
        transcripts.insert(neu, at: 0)
        selectedID = id
    }

    /// Ein älteres Transkript endgültig in den Papierkorb
    func aelteresLoeschen(_ id: UUID) {
        try? FileManager.default.trashItem(at: Self.globalerOrdner.appendingPathComponent("\(id.uuidString).json"), resultingItemURL: nil)
        aeltere.removeAll { $0.id == id }
    }

    private func write(_ t: Transcript) {
        let url = folder.appendingPathComponent("\(t.id.uuidString).json")
        if let data = try? JSONEncoder().encode(t) { try? data.write(to: url, options: .atomic) }
    }

    func transcript(_ id: UUID) -> Transcript? {
        transcripts.first { $0.id == id }
    }

    /// Änderungen übernehmen und kurz danach speichern.
    func update(_ t: Transcript) {
        guard let i = transcripts.firstIndex(where: { $0.id == t.id }) else { return }
        if transcripts[i] == t { return }
        transcripts[i] = t
        saveTasks[t.id]?.cancel()
        saveTasks[t.id] = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled, let self, let current = self.transcript(t.id) else { return }
            self.write(current)
            self.insProjekt(current)
        }
    }

    // MARK: - Projekt der Suite

    /// Ist das Transkript das Film-Transkript des geöffneten Projekts?
    func gehoertZumProjekt(_ t: Transcript) -> Bool {
        guard let p = projekt, let tp = t.projekt else { return false }
        return Self.gleich(tp, p.pfad)
    }

    /// Als CSV (Start; Ende; Sprecher; Text) in den Projektordner schreiben – bei jeder Änderung neu.
    private func insProjekt(_ t: Transcript) {
        guard gehoertZumProjekt(t), let p = projekt else { return }
        p.uebernehmen(Exporter.csv(t), t.title + ".csv")
    }

    /// Ein vorhandenes Transkript dem geöffneten Projekt zuordnen (ersetzt dort das bisherige Transkript).
    /// Dieses Transkript ist das Film-Transkript des Projekts (genau eines): die Listen nutzen es.
    func insProjektUebernehmen(_ id: UUID) {
        guard let p = projekt, var t = transcript(id) else { return }
        // bisheriges Film-Transkript ist ab jetzt nur noch Material zum Sichten
        for i in transcripts.indices where transcripts[i].id != id && gehoertZumProjekt(transcripts[i]) {
            transcripts[i].projekt = nil
            write(transcripts[i])
        }
        t.projekt = p.pfad
        if let i = transcripts.firstIndex(where: { $0.id == id }) { transcripts[i] = t }
        write(t)
        insProjekt(t)
    }

    /// Den im Projekt verknüpften Film laden; das Ergebnis geht automatisch ins Projekt.
    func filmAusProjekt() {
        guard let p = projekt, let film = p.film else { return }
        let job = Job(url: film, options: currentOptions)
        job.fuerProjekt = p.pfad
        job.state = .ready
        jobs.append(job)
        selectedID = job.id
    }

    // MARK: - Umbenennen von Personen

    /// Sprechernamen beim letzten Abgleich mit dem Projekt
    private var namenStand: [UUID: [Int: String]] = [:]

    private static func nameTeil(_ s: String) -> String {
        (s.components(separatedBy: ",").first ?? s).trimmingCharacters(in: .whitespaces)
    }

    func namensAenderungen() -> [(alt: String, neu: String)] {
        var out: [(alt: String, neu: String)] = []
        for t in transcripts {
            if let vorher = namenStand[t.id] {
                for (k, v) in vorher {
                    let alt = Self.nameTeil(v), neu = Self.nameTeil(t.speakerNames[k] ?? "")
                    if !alt.isEmpty, !neu.isEmpty, alt != neu { out.append((alt, neu)) }
                }
            }
            namenStand[t.id] = t.speakerNames
        }
        return out
    }

    func umbenennen(_ liste: [(alt: String, neu: String)]) {
        guard !liste.isEmpty else { return }
        for var t in transcripts {
            var geaendert = false
            for (k, v) in t.speakerNames {
                var n = v.trimmingCharacters(in: .whitespaces)
                for (alt, neu) in liste where !alt.isEmpty && !neu.isEmpty {
                    if n.compare(alt, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame { n = neu }
                    else if n.lowercased().hasPrefix(alt.lowercased() + ",") { n = neu + n.dropFirst(alt.count) }
                }
                if n != v.trimmingCharacters(in: .whitespaces) { t.speakerNames[k] = n; geaendert = true }
            }
            guard geaendert, let i = transcripts.firstIndex(where: { $0.id == t.id }) else { continue }
            transcripts[i] = t
            write(t)
            insProjekt(t)
            namenStand[t.id] = t.speakerNames
        }
    }

    /// Namen für die Sprecher: Personen aus dem Projekt
    var personenNamen: [String] { projekt?.personen ?? [] }

    func insert(_ t: Transcript, select: Bool = true) {
        transcripts.insert(t, at: 0)
        write(t)
        if select { selectedID = t.id }
    }

    func delete(_ id: UUID) {
        let index = transcripts.firstIndex { $0.id == id }
        transcripts.removeAll { $0.id == id }
        // In den Papierkorb statt endgültig löschen – falls man sich vertippt
        let file = folder.appendingPathComponent("\(id.uuidString).json")
        try? FileManager.default.trashItem(at: file, resultingItemURL: nil)
        if selectedID == id {
            // Nächsten Eintrag auswählen, damit man mehrere nacheinander löschen kann
            let i = min(index ?? 0, transcripts.count - 1)
            selectedID = i >= 0 ? transcripts[i].id : nil
        }
    }

    // MARK: - Timecode aus dem Bild

    /// Transkripte, bei denen gerade der Timecode im Bild gelesen wird
    @Published var tcLesen: Set<UUID> = []

    /// Sieht nach, ob im Bild ein Timecode mitläuft, und liest ihn dann für jeden Take aus.
    /// Läuft im Hintergrund; ohne Bild oder ohne Timecode passiert nichts.
    func bildTimecodeAutomatisch(_ id: UUID) {
        // Der Film eines Projekts beginnt immer bei 00:00:00 – dort keinen eingeblendeten Timecode übernehmen
        guard let t = transcript(id), t.projekt == nil, FileManager.default.fileExists(atPath: t.sourcePath) else { return }
        let url = t.sourceURL
        tcLesen.insert(id)
        Task {
            defer { tcLesen.remove(id) }
            guard await BildTimecode.laeuftMit(url),
                  let anker = try? await BildTimecode.scan(url), !anker.isEmpty,
                  var neu = transcript(id), neu.startTimecode == nil, neu.projekt == nil else { return }
            neu.bildTimecode = anker
            update(neu)
        }
    }

    // MARK: - Warteschlange

    /// Mehrere Dateien einer Aufnahme (z. B. die 512-MB-Teile eines Rekorders) als *ein* Transkript laden.
    /// Reihenfolge nach Dateiname, so wie Rekorder sie nummerieren.
    func addAlsEinTranskript(urls: [URL]) {
        let teile = urls.filter { Self.mediaExtensions.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        guard !teile.isEmpty else { return }
        let job = Job(urls: teile, options: currentOptions)
        job.state = .ready
        jobs.append(job)
        selectedID = job.id
    }

    func add(urls: [URL]) {
        var files: [URL] = []
        for url in urls {
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else { continue }
            if isDir.boolValue {
                let items = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])?
                    .compactMap { $0 as? URL } ?? []
                files += items.filter { Self.mediaExtensions.contains($0.pathExtension.lowercased()) }.sorted { $0.path < $1.path }
            } else {
                files.append(url)
            }
        }
        // Nur laden – transkribiert wird erst, wenn man die Einstellungen gewählt und "Los" gedrückt hat
        let options = currentOptions
        let newJobs = files.map { url -> Job in
            let job = Job(url: url, options: options)
            job.state = .ready
            return job
        }
        jobs += newJobs
        if let first = newJobs.first { selectedID = first.id }
    }

    /// Geladene Dateien mit den gewählten Einstellungen transkribieren.
    func start(_ toStart: [Job], options: JobOptions) {
        for job in toStart where job.state == .ready {
            job.options = options
            job.state = .waiting
        }
        Task { await processQueue() }
    }

    /// Bricht sofort ab: Der Eintrag verschwindet direkt, die Arbeit im Hintergrund wird gestoppt.
    func cancel(_ job: Job) {
        job.cancelFlag.cancel()
        runningTasks[job.id]?.cancel()
        if selectedID == job.id {
            selectedID = jobs.first(where: { $0.id != job.id })?.id ?? transcripts.first?.id
        }
        jobs.removeAll { $0.id == job.id }
    }

    /// Transkript zurücksetzen: mit neuen Einstellungen nochmal transkribieren, das Ergebnis ersetzt das alte.
    func reset(_ id: UUID, options: JobOptions) {
        guard let t = transcript(id) else { return }
        let job = Job(urls: [t.sourceURL] + (t.teile ?? []).map { URL(fileURLWithPath: $0) }, options: options)
        job.replaces = id
        job.fuerProjekt = t.projekt
        jobs.append(job)
        selectedID = job.id
        Task { await processQueue() }
    }

    func retry(_ job: Job) {
        jobs.removeAll { $0.id == job.id }
        let j = Job(urls: job.teile, options: job.options)
        j.replaces = job.replaces
        j.fuerProjekt = job.fuerProjekt
        jobs.append(j)
        selectedID = j.id
        Task { await processQueue() }
    }

    private func processQueue() async {
        guard !isProcessing else { return }
        isProcessing = true
        let activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .idleSystemSleepDisabled], reason: "Transkription läuft")
        defer {
            ProcessInfo.processInfo.endActivity(activity)
            isProcessing = false
        }

        var didFinish = false
        while let job = jobs.first(where: { $0.state == .waiting }) {
            job.state = .running
            job.phase = "Startet …"
            let engine = self.engine
            let task = Task<Transcript, Error> {
                try await engine.transcribe(
                    urls: job.teile, options: job.options, cancel: job.cancelFlag,
                    report: { phase, progress, preview in
                        Task { @MainActor in
                            guard !job.cancelFlag.isCancelled else { return }
                            // Innerhalb einer Phase soll der Balken nie zurückspringen
                            if phase != job.phase {
                                job.phase = phase
                                job.phaseSeit = Date()
                                job.progress = progress
                            } else {
                                job.progress = progress < 0 ? progress : max(job.progress, progress)
                            }
                            if let preview { job.preview = preview }
                        }
                    })
            }
            runningTasks[job.id] = task
            do {
                let transcript = try await task.value
                runningTasks[job.id] = nil
                if job.cancelFlag.isCancelled { continue }
                var t = transcript
                t.id = job.id
                t.startTimecode = job.options.startTimecode   // damit die Auswahl in der Seitenleiste erhalten bleibt
                if job.teile.count > 1 { t.teile = job.teile.dropFirst().map(\.path) }
                t.projekt = job.fuerProjekt
                if let oldID = job.replaces, let old = self.transcript(oldID) {
                    t.title = old.title   // selbst vergebenen Titel behalten
                    if job.options.startTimecode == nil { t.startTimecode = old.startTimecode }
                    delete(oldID)
                }
                jobs.removeAll { $0.id == job.id }
                insert(t, select: selectedID == job.id)
                insProjekt(t)
                didFinish = true
                // Kein Timecode von Hand eingegeben? Dann im Bild nachsehen, ob einer mitläuft (Tagessequenz)
                if t.startTimecode == nil, t.teile == nil { bildTimecodeAutomatisch(t.id) }
            } catch {
                runningTasks[job.id] = nil
                if job.cancelFlag.isCancelled || error is CancellationError {
                    jobs.removeAll { $0.id == job.id }
                } else {
                    job.state = .failed(error.localizedDescription)
                }
            }
        }
        if didFinish { NSSound(named: "Glass")?.play() }
    }
}
