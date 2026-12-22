import SwiftUI

/// Film oben links, rechts daneben das Eingabefeld zum Mitschreiben.
struct FilmArea: View {
    @EnvironmentObject var store: ProjectStore

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                PlayerView(player: store.player.player)
                    .frame(minWidth: 380, minHeight: 220)
                TimelineBar(player: store.player)
                    .frame(height: 26)
            }
            LoggingPanel(player: store.player)
                .frame(minWidth: 380, idealWidth: 460)
        }
    }
}

struct LoggingPanel: View {
    @EnvironmentObject var store: ProjectStore
    @ObservedObject var player: FilmPlayer
    @FocusState private var focused: Bool

    var body: some View {
        let p = store.project
        let frame = store.playheadFrame
        let row = store.row(store.activeRowID)
        let speaker = store.transcripts.speaker(at: frame, project: p)

        VStack(alignment: .leading, spacing: 12) {
            // Timecode
            HStack(alignment: .firstTextBaseline) {
                Text(TC.string(frame, fps: p.fps))
                    .font(.system(size: 30, weight: .semibold, design: .monospaced))
                Spacer()
                Text("Liste \(hms(TC.seconds(frame - p.recordStart, fps: p.fps)))")
                    .font(.system(.body, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            // Wer spricht
            if let speaker {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "waveform").foregroundStyle(.secondary)
                    Text(speaker.speaker).fontWeight(.semibold)
                    Text(speaker.text).lineLimit(2).foregroundStyle(.secondary)
                }
                .font(.callout)
            }

            Divider()

            if let row {
                let nr = (p.rows.firstIndex { $0.id == row.id } ?? 0) + 1
                HStack {
                    Text("Zeile \(nr)").font(.headline)
                    Text("ab \(hms(p.tcIn(row)))").monospacedDigit().foregroundStyle(.secondary)
                    Spacer()
                    let c = p.category(of: row)
                    Circle().fill(TrackColors.color(c.track)).frame(width: 8, height: 8)
                    Text(c.name).foregroundStyle(.secondary)
                }

                DescriptionField(rowID: row.id, placeholder: p.defaultMotiv(row, transcripts: store.transcripts), focused: $focused)

                HStack(spacing: 6) {
                    ForEach(Array(p.categories.prefix(9).enumerated()), id: \.offset) { i, c in
                        let on = p.category(of: row).id == c.id
                        Button {
                            store.update(row.id) { $0.categoryID = c.id }
                        } label: {
                            HStack(spacing: 4) {
                                Circle().fill(TrackColors.color(c.track)).frame(width: 7, height: 7)
                                Text(c.name).font(.caption)
                            }
                        }
                        .buttonStyle(.bordered)
                        .tint(on ? Color.accentColor : nil)
                        .help("Quelle: \(c.name) (⌃\(i + 1))")
                    }
                    Spacer()
                    Text(p.herkunft(row)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            } else {
                Text(p.filmDuration > 0 ? "Hier ist keine Zeile – Film abspielen und mit ⏎ Schnitte setzen."
                                        : "Film laden, abspielen und bei jedem Szenenwechsel ⏎ drücken.")
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            // Bedienung
            HStack(spacing: 10) {
                Button { player.togglePlay() } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").frame(width: 18)
                }
                .help("Abspielen / Anhalten (⌥ Leertaste)")
                Picker("", selection: $player.speed) {
                    Text("1×").tag(Float(1))
                    Text("2×").tag(Float(2))
                    Text("10×").tag(Float(10))
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 140)
                .help("Abspieltempo (⌥1, ⌥2, ⌥3)")
                if player.rate != 0 && player.rate != player.speed {
                    Text(player.rate < 0 ? "◀ \(tempoLabel(-player.rate))" : "▶ \(tempoLabel(player.rate))")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
                Picker("", selection: $store.tastenModus) {
                    ForEach(ProjectStore.TastenModus.allCases) { m in Text(m.label).tag(m) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 160)
                .help("Tasten: Pfeile ←/→ ±1 s, ↑ 5 s vor, ↓ 5 s zurück – oder J K L wie am Schnittplatz (←/→ 1 Bild, ↑ nächster, ↓ voriger Schnitt). A/S springen immer zum vorigen/nächsten Schnitt.")
                Button { store.springeZuSchnitt(vorwaerts: false) } label: { Label("Schnitt", systemImage: "backward.end.fill") }
                    .help("Zum vorigen Schnitt der EDL – zeigt dessen erstes Bild (A)")
                    .disabled(store.schnittFrames.isEmpty)
                Button { store.springeZuSchnitt(vorwaerts: true) } label: { Label("Schnitt", systemImage: "forward.end.fill") }
                    .help("Zum nächsten Schnitt der EDL – zeigt dessen erstes Bild (S)")
                    .disabled(store.schnittFrames.isEmpty)
                Spacer()
                Button("OT") { store.insertOT(); focused = true }
                    .help("„OT Name“ einsetzen – Name aus dem Transkript (⌃O)")
                Button("Schnitt ⏎") { store.schneidenUndBeschreiben(); focused = true }
                    .keyboardShortcut(.return, modifiers: .command)
                    .help("Zeile hier beenden, neue beginnt (⏎ im Textfeld oder ⌘⏎)")
            }
            Text(store.tastenModus == .analog
                 ? "⏎ Schnitt hier und Beschreibung tippen · ⏎ weiter zum nächsten Schnitt · ⇥ Vorschlag · ⌥␣ Start/Stopp · ↑ 5 s vor · ↓ 5 s zurück (auch beim Tippen) · ←/→ ±1 s · A/S Schnitt zurück/vor · Esc beendet das Tippen · ⌘D wie vorige"
                 : "⏎ Schnitt hier, Beschreibung tippen, ⏎ weiter zum nächsten Schnitt · J K L (mehrmals = schneller: 1×, 2×, 10×) · ←/→ 1 Bild · ↑ nächster, ↓ voriger Schnitt · Esc beendet das Tippen · ⌘D wie vorige")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(14)
        .onChange(of: player.seconds) {
            if !focused || store.row(store.activeRowID) == nil { store.followPlayhead() }
        }
        .onAppear { store.followPlayhead() }
        .onChange(of: store.fokusAnfrage) { focused = true }
        .onChange(of: store.fokusEnde) { focused = false }
    }
}

/// Beschreibung der aktiven Zeile. ⏎ = Schnitt an der aktuellen Stelle, ⇥ = Vorschlag übernehmen.
struct DescriptionField: View {
    @EnvironmentObject var store: ProjectStore
    let rowID: UUID
    let placeholder: String
    var focused: FocusState<Bool>.Binding

    var body: some View {
        let text = store.row(rowID)?.motiv ?? ""
        let suggestions = store.suggestions(for: text)
        VStack(alignment: .leading, spacing: 6) {
            TextField(placeholder.isEmpty ? "Was ist zu sehen? z. B. Schwester Maria im Marienstüberl" : placeholder,
                      text: Binding(get: { store.row(rowID)?.motiv ?? "" },
                                    set: { v in store.update(rowID) { $0.motiv = v.isEmpty ? nil : v } }))
                .textFieldStyle(.roundedBorder)
                .font(.title3)
                .focused(focused)
                .onSubmit {
                    store.beschreibungFertig()
                    focused.wrappedValue = false
                }
                .onKeyPress(.tab) {
                    guard let first = suggestions.first else { return .ignored }
                    let t = store.complete(text, with: first)
                    store.update(rowID) { $0.motiv = t }
                    return .handled
                }
            if !suggestions.isEmpty {
                HStack(spacing: 6) {
                    ForEach(suggestions, id: \.self) { s in
                        Button(s) {
                            let t = store.complete(text, with: s)
                            store.update(rowID) { $0.motiv = t }
                            focused.wrappedValue = true
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
        }
    }
}

/// Zeitleiste unter dem Film: Zeilen farbig nach Quelle, EDL-Schnitte als Striche, Abspielposition.
struct TimelineBar: View {
    @EnvironmentObject var store: ProjectStore
    @ObservedObject var player: FilmPlayer

    var body: some View {
        let p = store.project
        let start = p.filmDuration > 0 ? p.filmStart : p.recordStart
        let end = max(start + 1, p.filmDuration > 0 ? p.filmStart + p.filmDuration : (p.rows.last?.end ?? start + 1))
        let playhead = store.playheadFrame
        let active = store.activeRowID

        GeometryReader { geo in
            let w = geo.size.width
            let x = { (f: Int) -> CGFloat in CGFloat(f - start) / CGFloat(end - start) * w }
            Canvas { ctx, size in
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black.opacity(0.15)))
                for (i, r) in p.rows.enumerated() {
                    let c = TrackColors.color(p.category(of: r).track)
                    let rect = CGRect(x: x(r.start), y: 3, width: max(1, x(r.end) - x(r.start)), height: size.height - 6)
                    ctx.fill(Path(rect), with: .color(c.opacity(r.id == active ? 0.95 : (i % 2 == 0 ? 0.55 : 0.4))))
                    ctx.fill(Path(CGRect(x: x(r.start), y: 0, width: 1, height: size.height)), with: .color(.white.opacity(0.8)))
                }
                for s in p.shots {
                    ctx.fill(Path(CGRect(x: x(s.recordIn), y: size.height - 5, width: 0.5, height: 5)), with: .color(.white.opacity(0.5)))
                }
                ctx.fill(Path(CGRect(x: x(playhead) - 1, y: 0, width: 2, height: size.height)), with: .color(.red))
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                let f = start + Int(Double(g.location.x / max(1, w)) * Double(end - start))
                store.seek(frame: min(max(f, start), end))
            })
        }
    }
}

/// 2 → „2×“, 1.5 → „1,5×“
func tempoLabel(_ r: Float) -> String {
    r == r.rounded() ? "\(Int(r))×" : String(format: "%.1f×", r).replacingOccurrences(of: ".", with: ",")
}
