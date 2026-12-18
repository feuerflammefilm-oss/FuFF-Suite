import Foundation

/// Suche im öffentlichen Musikkatalog von Apple (iTunes Search API, ohne Konto). Liefert zu einem Dateinamen
/// wie „ISLE OF DOGS - THE HERO PACK“ meist Interpret und Album – bei Filmmusik ist der Interpret oft der Komponist.
/// Gesendet wird nur der Suchtext aus dem Dateinamen.
actor ITunesSuche {
    static let shared = ITunesSuche()
    private var last = Date.distantPast

    struct Treffer: Sendable {
        var titel: String
        var interpret: String
        var album: String
    }

    func suche(_ text: String) async -> Treffer? {
        let begriff = text.replacingOccurrences(of: " - ", with: " ").trimmingCharacters(in: .whitespaces)
        guard begriff.count >= 3 else { return nil }
        // höflich bleiben: höchstens eine Anfrage alle 1,5 Sekunden
        let wait = 1.5 - Date().timeIntervalSince(last)
        if wait > 0 { try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000)) }
        last = Date()
        var c = URLComponents(string: "https://itunes.apple.com/search")!
        c.queryItems = [URLQueryItem(name: "term", value: begriff), URLQueryItem(name: "media", value: "music"),
                        URLQueryItem(name: "entity", value: "song"), URLQueryItem(name: "limit", value: "8")]
        guard let url = c.url,
              let antwort = try? await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 12)),
              (antwort.1 as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: antwort.0) as? [String: Any],
              let results = json["results"] as? [[String: Any]] else { return nil }
        // Bester Treffer: die meisten Wörter des Dateinamens in Titel, Interpret und Album
        let woerter = Set(Self.woerter(text))
        var bester: (Int, Treffer)?
        for r in results {
            let t = Treffer(titel: r["trackName"] as? String ?? "", interpret: r["artistName"] as? String ?? "",
                            album: r["collectionName"] as? String ?? "")
            let gefunden = woerter.intersection(Self.woerter(t.titel + " " + t.interpret + " " + t.album)).count
            let titelTreffer = !woerter.isDisjoint(with: Self.woerter(t.titel))
            guard titelTreffer, gefunden >= min(2, woerter.count) else { continue }
            if gefunden > (bester?.0 ?? 0) { bester = (gefunden, t) }
        }
        return bester?.1
    }

    static func woerter(_ s: String) -> [String] {
        s.lowercased().folding(options: .diacriticInsensitive, locale: nil)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 3 && !["the", "and", "der", "die", "das", "ost", "soundtrack", "theme"].contains($0) }
    }
}
