import FuFFCore
import AppKit
import SwiftUI

/// Geladene Dateien, Sprecherspur, Filmbeginn, Bildrate
struct SettingsSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Dateien & Spuren").font(.title2.weight(.semibold))
            GroupBox("Geladene Dateien") {
                VStack(alignment: .leading, spacing: 6) {
                    fileRow("Transkript", model.session.transkript?.name, remove: nil)
                    fileRow("Übersetzung", model.session.uebersetzung?.name) { model.session.uebersetzung = nil }
                    ForEach(model.session.edls, id: \.name) { e in
                        fileRow("EDL", e.name) { model.session.edls.removeAll { $0.name == e.name } }
                    }
                    if model.session.edls.isEmpty { fileRow("EDL", nil, remove: nil) }
                    fileRow("Insertliste", model.session.insertliste.map { "\($0.name) – \(model.parsed.personen.count) Personen" }) {
                        model.session.insertliste = nil
                    }
                    filmRow
                    Button("Dateien hinzufügen …") { ContentView.openPanel(model) }
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(4)
            }
            GroupBox("OFF-Text-Spur – nur anhaken, wenn der OFF-Text (Scratch/VO) in der EDL liegt") {
                VStack(alignment: .leading, spacing: 4) {
                    if model.parsed.audioTracks.isEmpty {
                        Text("Keine EDL geladen – OFF-Text unter „Personen zuordnen“ festlegen.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(model.parsed.audioTracks, id: \.self) { t in
                        Toggle(isOn: Binding(get: { model.session.sprecherSpuren.contains(t) }, set: { on in
                            var s = Set(model.session.sprecherSpuren)
                            if on { s.insert(t) } else { s.remove(t) }
                            model.session.sprecherSpuren = s.sorted()
                        })) {
                            HStack {
                                Text(t).frame(width: 90, alignment: .leading)
                                Text((model.parsed.trackExamples[t] ?? []).joined(separator: " · "))
                                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                    }
                    Text("Text auf dieser Spur wird OFF-Text (fett). O-Ton-Spuren (Interviews, Kamera-Ton) hier NICHT anhaken. Liegt der OFF-Text nicht in der EDL, nichts anhaken und die Stimme unter „Personen zuordnen“ als OFF-Text markieren.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(4)
            }
            GroupBox("Zeit") {
                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                    GridRow {
                        Text("Filmbeginn (TC)").foregroundStyle(.secondary)
                        HStack {
                            TextField("automatisch", text: $model.session.filmStartTC).textFieldStyle(.roundedBorder).frame(width: 130)
                            Text("= 00:00 in der Liste · jetzt \(DialogSession.tcString(model.parsed.filmStartFrames, rate: model.session.rate))")
                                .foregroundStyle(.secondary)
                        }
                    }
                    GridRow {
                        Text("Bildrate").foregroundStyle(.secondary)
                        Picker("", selection: $model.session.bildrate) {
                            ForEach(FrameRate.all) { Text($0.label).tag($0.label) }
                        }
                        .labelsHidden().frame(width: 130)
                    }
                }
                .padding(4)
            }
            Text("Der Filmbeginn muss zum Anfang der Datei passen, die in FuFF Transcribe transkribiert wurde.")
                .font(.caption).foregroundStyle(.secondary)
            HStack { Spacer(); Button("Fertig") { dismiss() }.keyboardShortcut(.defaultAction) }
        }
        .padding(22)
        .frame(minWidth: 620, idealWidth: 680)
    }

    @ViewBuilder private var filmRow: some View {
        HStack {
            Text("Film").foregroundStyle(.secondary).frame(width: 90, alignment: .leading)
            Text(model.hasFilm ? (model.session.filmPfad as NSString).lastPathComponent : "— (optional, für Bauchbinden)")
                .lineLimit(1).truncationMode(.middle)
            Spacer()
            if let p = model.scanProgress {
                ProgressView(value: p).frame(width: 120)
                Button("Abbrechen") { model.cancelScan() }.controlSize(.small)
            } else if model.hasFilm {
                Button(model.session.einblendungen.isEmpty ? "Bauchbinden lesen" : "Erneut lesen") { model.scanFilm() }
                    .controlSize(.small)
                Button("Entfernen") { model.session.filmPfad = ""; model.session.einblendungen = [] }.controlSize(.small)
            }
        }
        if !model.session.einblendungen.isEmpty {
            Text(model.bauchbindenPersonen.isEmpty ? "Im Bild keine Namen aus der Insertliste gefunden."
                 : "Bauchbinden im Bild: \(model.bauchbindenPersonen.joined(separator: ", "))")
                .font(.caption).foregroundStyle(.secondary).padding(.leading, 98)
        }
    }

    private func fileRow(_ label: String, _ name: String?, remove: (() -> Void)?) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary).frame(width: 90, alignment: .leading)
            Text(name ?? "—").lineLimit(1).truncationMode(.middle)
            Spacer()
            if name != nil, let remove { Button("Entfernen", action: remove).controlSize(.small) }
        }
    }
}

/// Stimmen aus dem Transkript → Person / Sprecher
struct SpeakerSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Personen zuordnen").font(.title2.weight(.semibold))
            Text("Jede Stimme aus FuFF Transcribe einmal zuordnen – gilt für alle ihre Blöcke. Einblendungen (Insertliste mit Zeit, Bauchbinden-Clips in der EDL) gehen für den einzelnen Block vor.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                    GridRow {
                        Text("Stimme (aus FuFF Transcribe)").bold(); Text("Dauer").bold(); Text("Vorschlag").bold(); Text("Zuordnung").bold()
                    }
                    Divider()
                    ForEach(model.speakers) { s in row(s) }
                }
                .padding(4)
            }
            HStack { Spacer(); Button("Fertig") { dismiss() }.keyboardShortcut(.defaultAction) }
        }
        .padding(22)
        .frame(minWidth: 900, idealWidth: 980, minHeight: 420, idealHeight: 620)
    }

    private func row(_ s: SpeakerInfo) -> some View {
        let set = model.session.sprecherZuordnung[s.label] ?? SpeakerSetting()
        return GridRow {
            VStack(alignment: .leading, spacing: 2) {
                Text(s.label).bold()
                Text("ab \(DialogAnalysis.mmss(s.ersteZeit)) · \(s.bloecke)×").font(.caption).foregroundStyle(.secondary)
                Text(s.beispiel).font(.caption).italic().foregroundStyle(.secondary).lineLimit(3)
                    .frame(width: 300, alignment: .leading)
            }
            Text(DialogAnalysis.mmss(s.seconds)).monospacedDigit()
            VStack(alignment: .leading, spacing: 1) {
                Text(s.vorschlag.isEmpty ? "–" : s.vorschlag)
                Text([s.quelle, s.sprecherAnteil > 0.05 ? "\(Int(s.sprecherAnteil * 100)) % auf der Sprecherspur" : ""]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 4) {
            Menu(label(set)) {
                Button("Automatisch") { model.setSpeaker(s.label, SpeakerSetting(stimme: set.stimme)) }
                Button("OFF-Text") { model.setSpeaker(s.label, SpeakerSetting(rolle: .sprecher, stimme: set.rolle == .sprecher ? set.stimme : "")) }
                Button("Unbekannt") { model.setSpeaker(s.label, SpeakerSetting(rolle: .unbekannt)) }
                Divider()
                ForEach(model.personenNamen) { p in
                    Button(p.funktion.isEmpty ? p.name : "\(p.name) – \(p.funktion)") {
                        model.setSpeaker(s.label, SpeakerSetting(rolle: .person, name: p.name, funktion: p.funktion))
                    }
                }
                Divider()
                Button("Eigener Name / Funktion …") {
                    model.setSpeaker(s.label, SpeakerSetting(rolle: .person, name: "", funktion: ""))
                }
            }
            if set.rolle == .person {
                TextField("Name (z. B. Mitarbeiter Präparation)", text: Binding(get: { set.name }, set: { v in
                    var n = set; n.name = v; model.setSpeaker(s.label, n) })).textFieldStyle(.roundedBorder)
                TextField("Funktion", text: Binding(get: { set.funktion }, set: { v in
                    var n = set; n.funktion = v; model.setSpeaker(s.label, n) })).textFieldStyle(.roundedBorder)
            }
            if set.rolle == .sprecher {
                stimmFeld(s.label, set, "Sprecher/in (Name)",
                          hilfe: "Wer den OFF-Text spricht – steht in der Dialogliste links. Bei mehreren Sprecher/innen bekommt jede eine eigene Farbe.")
            } else if set.rolle != .unbekannt {
                stimmFeld(s.label, set, "Overvoice (nur bei Fremdsprache)",
                          hilfe: "Wer die Übersetzung dieser Person spricht. Jede Overvoice bekommt in der Dialogliste eine eigene Farbe.")
            }
            }
            .frame(width: 260)
        }
    }

    /// Name der Stimme (Sprecher/in oder Overvoice) mit Farbpunkt wie in der Word-Datei
    private func stimmFeld(_ label: String, _ set: SpeakerSetting, _ titel: String, hilfe: String) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(StimmFarben.zuordnung(model.blocks)[set.stimme].map { Color(hex: $0) } ?? Color.clear)
                .overlay(Circle().strokeBorder(Color.secondary.opacity(0.4)))
                .frame(width: 12, height: 12)
            TextField(titel, text: Binding(get: { set.stimme }, set: { v in
                var n = set; n.stimme = v; model.setSpeaker(label, n) })).textFieldStyle(.roundedBorder)
        }
        .help(hilfe)
    }

    private func label(_ s: SpeakerSetting) -> String {
        switch s.rolle {
        case .auto: return "Automatisch"
        case .sprecher: return "OFF-Text"
        case .unbekannt: return "Unbekannt"
        case .person: return s.name.isEmpty ? "Eigener Name …" : s.name
        }
    }
}

extension Color {
    /// „1F5FBF“ → Farbe
    init(hex: String) {
        let v = UInt32(hex, radix: 16) ?? 0
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
