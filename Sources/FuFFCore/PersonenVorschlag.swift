import SwiftUI

/// Personen des Projekts beim Tippen eines Namens vorschlagen: passende Namen erscheinen unter dem Feld,
/// ein Klick übernimmt Name und Funktion. Daneben ein Knopf mit allen Personen des Projekts.
public struct PersonenVorschlag: View {
    public typealias Eintrag = (name: String, funktion: String)
    let text: String
    let personen: [Eintrag]
    let waehlen: (Eintrag) -> Void

    public init(text: String, personen: [Eintrag], waehlen: @escaping (Eintrag) -> Void) {
        self.text = text
        self.personen = personen
        self.waehlen = waehlen
    }

    /// Passende Personen zum Getippten (Anfang eines Wortes im Namen), höchstens vier
    public static func passend(_ text: String, _ personen: [Eintrag]) -> [Eintrag] {
        let t = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard t.count >= 2 else { return [] }
        return Array(personen.filter { p in
            let n = p.name.lowercased()
            guard n != t else { return false }
            return n.hasPrefix(t) || n.split(separator: " ").contains { $0.hasPrefix(t) }
        }.prefix(4))
    }

    public var body: some View {
        let treffer = Self.passend(text, personen)
        if !treffer.isEmpty {
            HStack(spacing: 6) {
                Image(systemName: "person.crop.circle").foregroundStyle(.secondary)
                ForEach(treffer.indices, id: \.self) { i in
                    Button { waehlen(treffer[i]) } label: {
                        Text(treffer[i].funktion.isEmpty ? treffer[i].name : "\(treffer[i].name) · \(treffer[i].funktion)")
                            .lineLimit(1)
                    }
                    .buttonStyle(.bordered).controlSize(.small)
                    .help("Aus dem Projekt übernehmen")
                }
            }
        }
    }
}

/// Knopf mit allen Personen des Projekts (für ein Namensfeld)
public struct PersonenMenue: View {
    let personen: [PersonenVorschlag.Eintrag]
    let waehlen: (PersonenVorschlag.Eintrag) -> Void

    public init(personen: [PersonenVorschlag.Eintrag], waehlen: @escaping (PersonenVorschlag.Eintrag) -> Void) {
        self.personen = personen
        self.waehlen = waehlen
    }

    public var body: some View {
        if !personen.isEmpty {
            Menu {
                ForEach(personen.indices, id: \.self) { i in
                    Button(personen[i].funktion.isEmpty ? personen[i].name : "\(personen[i].name) – \(personen[i].funktion)") {
                        waehlen(personen[i])
                    }
                }
            } label: { Image(systemName: "person.crop.circle") }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .help("Person aus dem Projekt wählen")
        }
    }
}
