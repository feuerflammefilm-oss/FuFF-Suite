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
    @Published var projekt: TranskriptProjekt? { didSet { filmTranskriptZuordnen() } }

    /// Gibt es schon ein Transkript genau des Projektfilms, gehört es ohne weiteres Zutun zum Projekt
    /// (das neueste, falls mehrere) – sofern dem Projekt noch keines zugeordnet ist.
    private func filmTranskriptZuordnen() {
        guard let p = projekt, let film = p.film, !transcripts.contains(where: { gehoertZumProjekt($0) }) else { return }
        let pfad = film.standardizedFileURL.path
        if let t = transcripts.first(where: { URL(fileURLWithPath: $0.sourcePath).standardizedFileURL.path == pfad }) {
            insProjektUebernehmen(t.id)
        }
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

    private var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Transcribe Anything/Transcripts", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    init() { load() }

    // MARK: - Speichern / Laden

    private func load() {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let decoder = JSONDecoder()
        transcripts = files
            .filter { $0.pathExtension == "json" }
            .compactMap { try? decoder.decode(Transcript.self, from: Data(contentsOf: $0)) }
            .map { t -> Transcript in var t = t; t.splitAtPauses(); return t }
            .sorted { $0.createdAt > $1.createdAt }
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

    /// Gehört das Transkript zum geöffneten Projekt?
    func gehoertZumProjekt(_ t: Transcript) -> Bool {
        guard let p = projekt, let tp = t.projekt else { return false }
        return URL(fileURLWithPath: tp).standardizedFileURL == URL(fileURLWithPath: p.pfad).standardizedFileURL
    }

    /// Als CSV (Start; Ende; Sprecher; Text) in den Projektordner schreiben – bei jeder Änderung neu.
    private func insProjekt(_ t: Transcript) {
        guard gehoertZumProjekt(t), let p = projekt else { return }
        p.uebernehmen(Exporter.csv(t), t.title + ".csv")
    }

    /// Ein vorhandenes Transkript dem geöffneten Projekt zuordnen (ersetzt dort das bisherige Transkript).
    func insProjektUebernehmen(_ id: UUID) {
        guard let p = projekt, var t = transcript(id) else { return }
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
