import AppKit
import FuFFCore
import SwiftUI

/// Das geöffnete Projekt: Projektdaten und Personen. Alles wird automatisch gesichert.
struct ProjektView: View {
    @EnvironmentObject var projekte: ProjektStore
    @State private var bereich: Bereich = .personen

    enum Bereich: String, CaseIterable, Identifiable {
        case projektdaten = "Projektdaten"
        case personen = "Personen"
        case dateien = "Film & EDL"
        var id: String { rawValue }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(projekte.titel).font(.title2.weight(.semibold))
                    if let url = projekte.ordner?.url {
                        Text(url.path).font(.caption).foregroundStyle(.secondary)
                            .lineLimit(1).truncationMode(.middle)
                    }
                }
                Spacer()
                Picker("", selection: $bereich) {
                    ForEach(Bereich.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 360)
                Button {
                    if let url = projekte.ordner?.url { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                } label: {
                    Label("Im Finder", systemImage: "folder")
                }
                .help("Projektordner im Finder zeigen")
            }
            .padding(.horizontal, 22).padding(.vertical, 14)
            Divider()

            switch bereich {
            case .projektdaten: ProjektdatenForm(projekt: projektBinding)
            case .personen: PersonenListe(projekt: projektBinding)
            case .dateien: ProjektDateienView(projekt: projektBinding)
            }

            if !projekte.meldung.isEmpty {
                Divider()
                Text(projekte.meldung).foregroundStyle(.red).padding(8)
            }
        }
    }

    private var projektBinding: Binding<Projekt> {
        Binding(
            get: { projekte.ordner?.projekt ?? Projekt() },
            set: { projekte.ordner?.projekt = $0 }
        )
    }
}

// MARK: - Projektdaten

private struct ProjektdatenForm: View {
    @Binding var projekt: Projekt

    var body: some View {
        ScrollView {
            HStack(alignment: .top, spacing: 18) {
                VStack(spacing: 18) {
                    gruppe("Sendung") {
                        zeile("Sendetitel", $projekt.produktion.sendetitel)
                        zeile("Folge- / Untertitel", $projekt.produktion.untertitel)
                        zeile("Produktionsnummer", $projekt.produktion.produktionsnummer, hinweis: "Nummer des Senders")
                        zeile("Folgenummer", $projekt.produktion.folgenummer)
                        zeile("Material-Nummer", $projekt.produktion.materialnummer)
                        GridRow {
                            Text("Produktionsart").foregroundStyle(.secondary).gridColumnAlignment(.trailing)
                            Picker("", selection: $projekt.produktion.produktionsart) {
                                Text("—").tag("")
                                Text("Eigenproduktion").tag("Eigenproduktion")
                                Text("Auftragsproduktion").tag("Auftragsproduktion")
                                Text("Koproduktion").tag("Koproduktion")
                            }
                            .labelsHidden()
                        }
                    }
                    gruppe("Ausstrahlung") {
                        GridRow {
                            Text("Art").foregroundStyle(.secondary).gridColumnAlignment(.trailing)
                            Picker("", selection: $projekt.produktion.aufzeichnung) {
                                Text("Aufzeichnung").tag(true)
                                Text("Live").tag(false)
                            }
                            .pickerStyle(.segmented).labelsHidden()
                        }
                        zeile("1. Sendedatum", $projekt.produktion.sendedatum1, hinweis: "TT.MM.JJJJ")
                        zeile("Sendezeit von", $projekt.produktion.sendezeit1Von, hinweis: "hh:mm")
                        zeile("Sendezeit bis", $projekt.produktion.sendezeit1Bis, hinweis: "hh:mm")
                        zeile("2. Sendedatum", $projekt.produktion.sendedatum2, hinweis: "TT.MM.JJJJ")
                        zeile("Sendezeit von", $projekt.produktion.sendezeit2Von, hinweis: "hh:mm")
                        zeile("Sendezeit bis", $projekt.produktion.sendezeit2Bis, hinweis: "hh:mm")
                        zeile("Sendebereich", $projekt.produktion.sendebereich, hinweis: "z. B. ORF 2")
                    }
                }
                VStack(spacing: 18) {
                    gruppe("Beim Sender") {
                        zeile("S-Verantwortl. / Redakteur", $projekt.produktion.sendungsverantwortlich)
                        zeile("Für die Richtigkeit", $projekt.produktion.fuerRichtigkeit)
                    }
                    gruppe("Firma") {
                        zeile("Firma / Dienststelle", $projekt.produktion.firma)
                        zeile("Telefon", $projekt.produktion.telefon)
                        zeile("Abteilung", $projekt.produktion.abteilung)
                        zeile("Verfasser-Code", $projekt.produktion.verfasserCode)
                        zeile("Nummer", $projekt.produktion.nummer)
                    }
                    Label {
                        Text("Regie, Produzent, Autor/Gestaltung, Sprecher/in und Redaktion trägst du nur unter **Personen** ein. Die Felder der Sender-Formulare werden daraus gefüllt. Die Firmenangaben werden für jedes neue Projekt übernommen.")
                            .font(.callout).foregroundStyle(.secondary)
                    } icon: {
                        Image(systemName: "info.circle").foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 4)
                }
            }
            .padding(22)
        }
    }

    private func gruppe<C: View>(_ titel: String, @ViewBuilder _ inhalt: () -> C) -> some View {
        GroupBox(titel) {
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 9) { inhalt() }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func zeile(_ titel: String, _ wert: Binding<String>, hinweis: String = "") -> some View {
        GridRow {
            Text(titel).foregroundStyle(.secondary).gridColumnAlignment(.trailing)
            TextField(hinweis, text: wert).textFieldStyle(.roundedBorder).frame(minWidth: 200)
        }
    }
}

// MARK: - Personen

private struct PersonenListe: View {
    @Binding var projekt: Projekt
    @State private var filter: Filter = .alle

    enum Filter: String, CaseIterable, Identifiable {
        case alle = "Alle", protagonisten = "Protagonist/innen", team = "Team"
        var id: String { rawValue }
    }

    private let spalten: [Liste] = [.insert, .abspann, .dialogliste, .akm, .schnittliste, .stabliste]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("", selection: $filter) {
                    ForEach(Filter.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 330)
                Spacer()
                Text("Die Funktion setzt die Häkchen vor, du kannst sie danach frei ändern.")
                    .font(.callout).foregroundStyle(.secondary)
                Button {
                    projekt.personen.append(Person(name: "", rolle: filter == .team ? .team : .protagonist, funktion: ""))
                } label: {
                    Label("Person", systemImage: "plus")
                }
                .keyboardShortcut("+", modifiers: .command)
                .help("Person hinzufügen (⌘+)")
            }
            .padding(.horizontal, 22).padding(.vertical, 10)

            if projekt.personen.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "person.2").font(.system(size: 34)).foregroundStyle(.secondary)
                    Text("Noch keine Personen").font(.headline)
                    Text("Protagonist/innen und Team einmal hier eintragen – Insertliste, Abspann, AKM-Liste und Schnittliste nehmen sie von hier.")
                        .foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 420)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                ScrollView {
                    Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                        GridRow {
                            Text("Name").gridColumnAlignment(.leading)
                            Text("Rolle")
                            Text("Funktion")
                            ForEach(spalten) { Text($0.titel).gridColumnAlignment(.center) }
                            Text("")
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        Divider().gridCellUnsizedAxes(.horizontal)

                        ForEach(sichtbar) { person in
                            PersonZeile(person: binding(person.id), spalten: spalten) {
                                projekt.personen.removeAll { $0.id == person.id }
                            }
                        }
                    }
                    .padding(.horizontal, 22).padding(.vertical, 8)
                }
            }
        }
    }

    private var sichtbar: [Person] {
        switch filter {
        case .alle: return projekt.personen
        case .protagonisten: return projekt.personen.filter { $0.rolle == .protagonist }
        case .team: return projekt.personen.filter { $0.rolle == .team }
        }
    }

    /// Bindung über die ID statt über den Index – so bleibt Löschen stabil.
    private func binding(_ id: UUID) -> Binding<Person> {
        Binding(
            get: { projekt.personen.first { $0.id == id } ?? Person(id: id, name: "", rolle: .team, funktion: "") },
            set: { neu in
                if let i = projekt.personen.firstIndex(where: { $0.id == id }) { projekt.personen[i] = neu }
            }
        )
    }
}

private struct PersonZeile: View {
    @Binding var person: Person
    let spalten: [Liste]
    let loeschen: () -> Void

    var body: some View {
        GridRow {
            TextField("Name", text: $person.name)
                .textFieldStyle(.roundedBorder)
                .frame(minWidth: 170)
            Picker("", selection: rolle) {
                ForEach(PersonenRolle.allCases, id: \.self) { Text($0.titel).tag($0) }
            }
            .labelsHidden()
            .frame(width: 140)
            HStack(spacing: 4) {
                TextField(person.rolle == .team ? "z. B. Kamera" : "z. B. Bürgermeisterin", text: $person.funktion)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 150)
                    .onSubmit { vorbelegen() }
                if person.rolle == .team {
                    Menu {
                        ForEach(Person.funktionsvorschlaege, id: \.self) { f in
                            Button(f) { person.funktion = f; vorbelegen() }
                        }
                    } label: {
                        Image(systemName: "chevron.down")
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("Funktion auswählen")
                }
            }
            ForEach(spalten) { liste in
                Toggle("", isOn: haken(liste))
                    .toggleStyle(.checkbox)
                    .labelsHidden()
                    .gridColumnAlignment(.center)
                    .help("\(person.name.isEmpty ? "Person" : person.name) auf \(liste.titel)")
            }
            Button(role: .destructive, action: loeschen) {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .help("Person entfernen")
        }
    }

    /// Rolle ändern setzt die Häkchen neu vor
    private var rolle: Binding<PersonenRolle> {
        Binding(
            get: { person.rolle },
            set: { neu in
                person.rolle = neu
                vorbelegen()
            }
        )
    }

    private func vorbelegen() {
        person.listen = Person.vorbelegung(rolle: person.rolle, funktion: person.funktion)
    }

    private func haken(_ liste: Liste) -> Binding<Bool> {
        Binding(
            get: { person.listen.contains(liste) },
            set: { an in
                if an { person.listen.insert(liste) } else { person.listen.remove(liste) }
            }
        )
    }
}
