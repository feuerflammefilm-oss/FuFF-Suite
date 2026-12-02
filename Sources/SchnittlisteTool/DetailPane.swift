import SwiftUI

/// Rechte Seite: Angaben der ausgewählten Zeile, enthaltene Clips und gesprochener Text.
struct DetailPane: View {
    @EnvironmentObject var store: ProjectStore

    var body: some View {
        let rows = store.selectedRows
        Group {
            if rows.count == 1, let row = rows.first {
                RowDetail(row: row)
            } else if rows.count > 1 {
                MultiDetail(rows: rows)
            } else {
                VStack(spacing: 8) {
                    Text("Keine Zeile ausgewählt")
                        .font(.headline)
                    Text("Mehrere Zeilen mit ⇧ oder ⌘ auswählen und mit ⌘J zusammenfassen.")
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(.secondary)
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(.background)
    }
}

struct RowDetail: View {
    @EnvironmentObject var store: ProjectStore
    let row: Row

    var body: some View {
        let p = store.project
        let nr = (p.rows.firstIndex { $0.id == row.id } ?? 0) + 1
        let shots = p.shots(of: row)
        let spoken = store.transcripts.spoken(in: row, project: p)
        let category = p.category(of: row)

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Zeile \(nr)  ·  \(hms(p.length(row)))").font(.title3.weight(.semibold))
                    HStack(spacing: 10) {
                        TCField(label: "In", frames: row.start - p.recordStart, fps: p.fps) {
                            store.project.setStart(row.id, to: $0 + p.recordStart)
                        }
                        TCField(label: "Out", frames: row.end - p.recordStart, fps: p.fps) {
                            store.project.setEnd(row.id, to: $0 + p.recordStart)
                        }
                    }
                    if p.filmPath != nil {
                        HStack {
                            Button("In = Film") { store.project.setStart(row.id, to: store.playheadFrame) }
                            Button("Out = Film") { store.project.setEnd(row.id, to: store.playheadFrame) }
                        }
                        .controlSize(.small)
                        .help("In- bzw. Out-Punkt auf die aktuelle Stelle im Film setzen")
                    }
                }

                Field("Motiv / Beschreibung") {
                    TextField("", text: store.binding(row.id, \.motiv) { p.motiv(row, transcripts: store.transcripts) },
                              axis: .vertical)
                        .lineLimit(2...5)
                }

                Field("Quelle") {
                    Picker("", selection: Binding(
                        get: { row.categoryID ?? UUID(uuidString: "00000000-0000-0000-0000-000000000000")! },
                        set: { id in store.update(row.id) { $0.categoryID = p.category(id) == nil ? nil : id } })) {
                        Text("Nach Spur (\(category.name))").tag(UUID(uuidString: "00000000-0000-0000-0000-000000000000")!)
                        Divider()
                        ForEach(p.categories) { c in
                            Text("V\(c.track) · \(c.name)").tag(c.id)
                        }
                    }
                    .labelsHidden()
                }

                Field("Herkunft / Urheber / Lizenzgeber") {
                    HStack {
                        TextField(p.defaultHerkunft(row), text: store.binding(row.id, \.herkunft) { p.herkunft(row) })
                        Menu {
                            ForEach(p.knownHerkunft, id: \.self) { h in
                                Button(h) { store.update(row.id) { $0.herkunft = h } }
                            }
                        } label: { Image(systemName: "chevron.down") }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }
                    .help("Produktionsfirma, ORF-Archiv oder Lieferant wie Artlist")
                }
                Field("Rechteumfang") {
                    RechteField(rowID: row.id, value: p.rechte(row))
                }

                if let first = shots.first {
                    Button("Für alle Clips „\(first.name)“ übernehmen") { store.applyToClip(row) }
                        .help("Beschreibung, Quelle und Herkunft als Regel speichern – gilt dann überall, wo dieser Clip vorkommt.")
                }

                if !spoken.isEmpty {
                    Divider()
                    Text("Gesprochen").font(.headline)
                    ForEach(Array(spoken.enumerated()), id: \.offset) { _, part in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(part.speaker).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            Text(part.text).textSelection(.enabled)
                        }
                    }
                }

                if !shots.isEmpty {
                Divider()
                Text(shots.count == 1 ? "1 Clip" : "\(shots.count) Clips").font(.headline)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(shots.enumerated()), id: \.offset) { _, s in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("V\(s.track)")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(TrackColors.color(s.track), in: RoundedRectangle(cornerRadius: 3))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(s.name).lineLimit(1).truncationMode(.middle)
                                Text("Quelle \(TC.string(s.sourceIn, fps: p.fps))  ·  \(TC.string(s.recordIn - p.recordStart, fps: p.fps)) – \(TC.string(s.recordOut - p.recordStart, fps: p.fps))")
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct MultiDetail: View {
    @EnvironmentObject var store: ProjectStore
    let rows: [Row]

    var body: some View {
        let p = store.project
        let total = rows.reduce(0) { $0 + p.length($1) }
        VStack(alignment: .leading, spacing: 14) {
            Text("\(rows.count) Zeilen ausgewählt").font(.title3.weight(.semibold))
            Text("zusammen \(hms(total))").monospacedDigit().foregroundStyle(.secondary)
            Button("Zu einer Zeile zusammenfassen") { store.mergeSelection() }
                .keyboardShortcut("j")
            Divider()
            Text("Quelle für alle setzen").font(.headline)
            ForEach(p.categories) { c in
                Button {
                    for r in rows { store.update(r.id) { $0.categoryID = c.id } }
                } label: {
                    HStack {
                        Circle().fill(TrackColors.color(c.track)).frame(width: 8, height: 8)
                        Text("V\(c.track) · \(c.name)")
                    }
                }
            }
            Text("Herkunft für alle setzen").font(.headline)
            Menu("Herkunft wählen") {
                ForEach(p.knownHerkunft, id: \.self) { h in
                    Button(h) { for r in rows { store.update(r.id) { $0.herkunft = h } } }
                }
            }
            .fixedSize()
            Spacer()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Rechteumfang: zwei feste Werte oder "Sonstiges" mit eigenem Text.
struct RechteField: View {
    @EnvironmentObject var store: ProjectStore
    let rowID: UUID
    let value: String
    private static let other = "Sonstiges …"

    var body: some View {
        let isOther = !Project.rechteOptions.contains(value)
        VStack(alignment: .leading, spacing: 6) {
            Picker("", selection: Binding(
                get: { isOther ? Self.other : value },
                set: { v in store.update(rowID) { $0.rechte = v == Self.other ? "" : v } })) {
                ForEach(Project.rechteOptions, id: \.self) { Text($0).tag($0) }
                Text(Self.other).tag(Self.other)
            }
            .labelsHidden()
            if isOther {
                TextField("z. B. 3 Ausstrahlungen, 5 Jahre", text: Binding(
                    get: { value },
                    set: { v in store.update(rowID) { $0.rechte = v } }))
            }
        }
    }
}

/// Timecode-Eingabe (hh:mm:ss:ff), übernimmt bei ⏎ oder beim Verlassen.
struct TCField: View {
    let label: String
    let frames: Int
    let fps: Int
    /// false = nur hh:mm:ss (z. B. in der Tabelle)
    var showFrames = true
    var width: CGFloat = 96
    var plain = false
    let commit: (Int) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 4) {
            if !label.isEmpty { Text(label).foregroundStyle(.secondary) }
            field
                .monospacedDigit()
                .frame(width: width)
                .focused($focused)
                .onSubmit(apply)
                .onChange(of: focused) { if !focused { apply() } }
        }
        .onAppear { text = format(frames) }
        .onChange(of: frames) { text = format(frames) }
    }

    @ViewBuilder private var field: some View {
        if plain {
            TextField(showFrames ? "00:00:00:00" : "00:00:00", text: $text).textFieldStyle(.plain)
        } else {
            TextField(showFrames ? "00:00:00:00" : "00:00:00", text: $text)
        }
    }

    private func format(_ f: Int) -> String { showFrames ? TC.string(f, fps: fps) : TC.hms(f, fps: fps) }

    private func apply() {
        guard let f = TC.frames(text, fps: fps) else {
            text = format(frames)
            return
        }
        // nur hh:mm:ss eingegeben und Sekunde unverändert → Frames nicht verlieren
        if !showFrames, f / fps == frames / fps { text = format(frames); return }
        if f != frames { commit(f) }
        text = format(f)
    }
}

struct Field<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            content
        }
    }
}
