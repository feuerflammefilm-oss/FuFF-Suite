import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var store: Store
    @State private var isDropTargeted = false

    var body: some View {
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 240, ideal: 280, max: 380)
        } detail: {
            detail
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    Task { @MainActor in store.add(urls: [url]) }
                }
            }
            return true
        }
        .sheet(isPresented: Binding(get: { store.resetID != nil }, set: { if !$0 { store.resetID = nil } })) {
            if let id = store.resetID, let t = store.transcript(id) {
                ResetSheet(transcript: t).environmentObject(store)
            }
        }
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [9]))
                    .padding(6)
                    .allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder
    private var detail: some View {
        if let id = store.selectedID, let job = store.jobs.first(where: { $0.id == id }) {
            JobDetailView(job: job)
        } else if let id = store.selectedID, store.transcript(id) != nil {
            TranscriptView(id: id)
                .id(id)
        } else {
            EmptyStateView()
        }
    }
}

struct EmptyStateView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "waveform.and.mic")
                .font(.system(size: 54, weight: .light))
                .foregroundStyle(.secondary)
            Text("Audio- oder Videodateien hierher ziehen")
                .font(.title2)
            Text("Interviews, Podcasts, Meetings, Videos – alles wird direkt auf deinem Mac transkribiert.")
                .foregroundStyle(.secondary)
            if let p = store.projekt {
                if p.film != nil {
                    Button("Film aus dem Projekt transkribieren") { store.filmAusProjekt() }
                        .controlSize(.large)
                        .buttonStyle(.borderedProminent)
                        .padding(.top, 6)
                        .help("Lädt den Film, der im Projekt „\(p.titel)“ verknüpft ist. Das Transkript geht danach automatisch ins Projekt.")
                } else {
                    Text("Im Projekt ist noch kein Film verknüpft – unter „Projekt“ verknüpfen.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(.top, 6)
                }
            }
            HStack(spacing: 10) {
                Button("Dateien auswählen …") { openFiles(store: store) }
                Button("Teile einer Aufnahme …") { openParts(store: store) }
                    .help("Mehrere Dateien einer Aufnahme (z. B. die 512-MB-Teile eines Rekorders) als ein Transkript")
            }
            .controlSize(.large)
            .padding(.top, 6)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Seitenleiste

struct SidebarView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(spacing: 0) {
            List(selection: $store.selectedID) {
                if let p = store.projekt {
                    Section("Projekt") {
                        if p.film != nil {
                            Button { store.filmAusProjekt() } label: {
                                Label("Film transkribieren", systemImage: "film")
                            }
                            .buttonStyle(.plain)
                            .help("Den im Projekt verknüpften Film laden – das Transkript geht danach automatisch ins Projekt")
                        } else {
                            Text("Kein Film verknüpft").foregroundStyle(.secondary)
                        }
                    }
                }
                if !store.jobs.isEmpty {
                    Section("Geladen / in Arbeit") {
                        ForEach(store.jobs) { job in
                            JobRow(job: job).tag(job.id)
                        }
                    }
                }
                Section("Transkripte") {
                    if store.transcripts.isEmpty {
                        Text("Noch keine").foregroundStyle(.secondary)
                    }
                    ForEach(store.transcripts) { t in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Text(t.title).lineLimit(1)
                                if store.gehoertZumProjekt(t) {
                                    Text("Film").font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 5).padding(.vertical, 1)
                                        .background(Color.secondary.opacity(0.18), in: Capsule())
                                        .help("Film-Transkript des Projekts – die Listen nutzen dieses Transkript")
                                }
                            }
                            Text("\(t.createdAt.formatted(date: .abbreviated, time: .shortened)) · \(TimeFormat.clock(t.duration))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .tag(t.id)
                        .contextMenu {
                            Button("Zurücksetzen und neu transkribieren …") {
                                store.resetID = t.id
                            }
                            .disabled(!FileManager.default.fileExists(atPath: t.sourcePath))
                            if store.projekt != nil && !store.gehoertZumProjekt(t) {
                                Button("Als Film-Transkript verwenden") { store.insProjektUebernehmen(t.id) }
                            }
                            Button("Originaldatei im Finder zeigen") {
                                NSWorkspace.shared.activateFileViewerSelecting([t.sourceURL])
                            }
                            Divider()
                            Button("Löschen", role: .destructive) { store.delete(t.id) }
                        }
                    }
                }
                if !store.aeltere.isEmpty {
                    Section {
                        DisclosureGroup("Ältere Transkripte ohne Projekt (\(store.aeltere.count))") {
                            ForEach(store.aeltere) { t in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(t.title).lineLimit(1).foregroundStyle(.secondary)
                                    Text(t.createdAt.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.tertiary)
                                }
                                .contextMenu {
                                    Button("In dieses Projekt holen") { store.insProjektHolen(t.id) }
                                    Divider()
                                    Button("Löschen", role: .destructive) { store.aelteresLoeschen(t.id) }
                                }
                                .help("Rechtsklick: in dieses Projekt holen")
                            }
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            // Backspace / Entf löscht das ausgewählte Transkript
            .onDeleteCommand {
                if let id = store.selectedID, store.transcript(id) != nil { store.delete(id) }
            }

        }
        .toolbar {
            ToolbarItem {
                Button { openFiles(store: store) } label: { Label("Hinzufügen", systemImage: "plus") }
                    .help("Dateien laden (⌘O) – danach Einstellungen wählen und „Los“ drücken")
            }
        }
    }

}

struct JobRow: View {
    @ObservedObject var job: Job

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(job.anzeigeName).lineLimit(1)
            switch job.state {
            case .ready:
                Text("Bereit – Einstellungen wählen").font(.caption).foregroundStyle(.secondary)
            case .waiting:
                Text("Wartet").font(.caption).foregroundStyle(.secondary)
            case .running:
                if job.progress < 0 {
                    ProgressView().progressViewStyle(.linear).controlSize(.small)
                } else {
                    ProgressView(value: job.progress).controlSize(.small)
                }
            case .failed:
                Text("Fehler").font(.caption).foregroundStyle(.red)
            }
        }
    }
}

struct JobDetailView: View {
    @EnvironmentObject var store: Store
    @ObservedObject var job: Job

    // Zuletzt gewählte Einstellungen werden für die nächste Datei gemerkt
    @AppStorage("language") private var language = ""
    @AppStorage("speakers") private var speakers = 0
    @AppStorage("quality") private var quality = Quality.best
    @State private var startTC = ""

    private var parsedTC: TimeFormat.Parsed { TimeFormat.parse(startTC) }

    private var readyJobs: [Job] { store.jobs.filter { $0.state == .ready } }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(job.anzeigeName).font(.title2.weight(.semibold))
            if job.teile.count > 1 {
                Text("Eine Aufnahme aus \(job.teile.count) Teilen: " + job.teile.map(\.lastPathComponent).joined(separator: " · "))
                    .font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
            }
            if job.fuerProjekt != nil {
                Label("Das fertige Transkript geht automatisch ins Projekt.", systemImage: "folder")
                    .font(.callout).foregroundStyle(.secondary)
            }

            switch job.state {
            case .ready:
                Label("Geladen – wähle unten die Einstellungen und drück auf „Los“.", systemImage: "checkmark.circle")
                    .foregroundStyle(.secondary)
            case .waiting:
                Label("Wartet auf die vorherige Datei", systemImage: "clock").foregroundStyle(.secondary)
            case .running:
                VStack(alignment: .leading, spacing: 6) {
                    Text(job.phase)
                    if job.progress < 0 {
                        ProgressView().progressViewStyle(.linear)
                    } else {
                        ProgressView(value: job.progress)
                    }
                    TimelineView(.periodic(from: .now, by: 1)) { kontext in
                        let sekunden = max(0, Int(kontext.date.timeIntervalSince(job.phaseSeit)))
                        let seit = String(format: "läuft seit %d:%02d", sekunden / 60, sekunden % 60)
                        Text(job.progress < 0 ? seit : "\(Int(job.progress * 100)) % · \(seit)")
                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
            case .failed(let message):
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
                Button("Erneut versuchen") { store.retry(job) }
            }

            if !job.preview.isEmpty {
                GroupBox("Bisher erkannt") {
                    ScrollView {
                        Text(job.preview)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .defaultScrollAnchor(.bottom)
                }
            }
            Spacer()
            if job.state == .ready {
                Divider()
                settings
            }
            HStack {
                Spacer()
                Button(job.state == .running ? "Abbrechen" : "Entfernen", role: .destructive) { store.cancel(job) }
                if job.state == .ready {
                    if readyJobs.count > 1 {
                        Button("Alle \(readyJobs.count) starten") { store.start(readyJobs, options: chosen) }
                            .disabled(parsedTC == .invalid)
                            .help("Alle geladenen Dateien mit diesen Einstellungen transkribieren")
                    }
                    Button("Los") { store.start([job], options: chosen) }
                        .disabled(parsedTC == .invalid)
                        .keyboardShortcut(.defaultAction)
                        .controlSize(.large)
                        .help("Diese Datei mit den gewählten Einstellungen transkribieren")
                }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var chosen: JobOptions {
        var o = JobOptions(language: language, speakers: speakers, quality: quality)
        if case .value(let v) = parsedTC { o.startTimecode = v }
        return o
    }

    private var settings: some View {
        Form {
            Picker("Sprache", selection: $language) {
                ForEach(LanguageOption.all) { Text($0.name).tag($0.code) }
            }
            .help("In welcher Sprache wird gesprochen? „Automatisch“ erkennt sie selbst.")
            Picker("Sprecher", selection: $speakers) {
                Text("Automatisch").tag(0)
                Text("Nur eine Person").tag(1)
                ForEach(2...10, id: \.self) { Text("\($0) Personen").tag($0) }
            }
            .help("Wie viele Personen sprechen? Wenn du es weißt, wird die Zuordnung genauer.")
            Picker("Genauigkeit", selection: $quality) {
                ForEach(Quality.allCases) { Text($0.title).tag($0) }
            }
            .help("Beste Qualität ist genauer, Schneller ist flotter.")
            LabeledContent("Start-Timecode") {
                VStack(alignment: .leading, spacing: 2) {
                    TextField("", text: $startTC, prompt: Text("00:00:00"))
                        .font(.body.monospacedDigit())
                        .frame(width: 110)
                    if parsedTC == .invalid {
                        Text("Format hh:mm:ss, z. B. 10:00:00").font(.caption).foregroundStyle(.red)
                    }
                }
            }
            .help("Timecode, bei dem die Aufnahme beginnt (hh:mm:ss). Alle Zeitangaben im Transkript zählen dann ab hier. Leer lassen = ab 00:00:00.")
        }
        .pickerStyle(.menu)
        .frame(maxWidth: 420, alignment: .leading)
    }
}
