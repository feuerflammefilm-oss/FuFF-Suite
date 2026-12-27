import AVFoundation
import CoreGraphics
import Foundation
import Vision

/// Ab Sekunde `datei` der Datei zeigt das Bild den Timecode `tc` (Sekunden, mit Bruchteil aus den Frames);
/// bis zum nächsten Anker läuft er gleichmäßig weiter.
struct TCAnker: Codable, Hashable, Sendable {
    var datei: Double
    var tc: Double
}

/// Liest den ins Bild eingeblendeten Timecode (z. B. links oben in der Tagessequenz) – lokal mit Apples
/// Texterkennung, nichts verlässt den Mac. Es wird nur alle paar Sekunden ein Bild gelesen; springt der
/// Timecode (neuer Take), wird die Sprungstelle genau gesucht.
enum BildTimecode {
    /// Ein Timecode-Wert aus einem Text wie „11:02:05:12“ (auch mit ; oder . als Trenner).
    static func lies(_ text: String, fps: Double) -> Double? {
        let muster = #"(\d{1,2})\s*[:;.]\s*(\d{2})\s*[:;.]\s*(\d{2})\s*[:;.]\s*(\d{2})"#
        guard let r = text.range(of: muster, options: .regularExpression) else { return nil }
        let z = text[r].split(whereSeparator: { ":;. ".contains($0) }).compactMap { Double($0) }
        guard z.count == 4, z[1] < 60, z[2] < 60, z[3] < max(fps, 30) else { return nil }
        return z[0] * 3600 + z[1] * 60 + z[2] + z[3] / fps
    }

    final class Leser {
        let gen: AVAssetImageGenerator
        let fps: Double
        let dauer: Double

        init(_ url: URL) async throws {
            let asset = AVURLAsset(url: url)
            dauer = try await asset.load(.duration).seconds
            let spur = try await asset.loadTracks(withMediaType: .video).first
            guard dauer.isFinite, dauer > 0, let spur else { throw NSError(domain: "FuFF", code: 1, userInfo: [NSLocalizedDescriptionKey: "Kein Bild in \(url.lastPathComponent)"]) }
            let r = Double(try await spur.load(.nominalFrameRate))
            fps = r > 1 ? r.rounded() : 25
            gen = AVAssetImageGenerator(asset: asset)
            gen.appliesPreferredTrackTransform = true
            gen.maximumSize = CGSize(width: 1280, height: 720)
            gen.requestedTimeToleranceBefore = .zero
            gen.requestedTimeToleranceAfter = .zero
        }

        /// Timecode im Bild bei Sekunde `t` – der Timecode, der am weitesten oben links steht.
        func tc(bei t: Double) async -> Double? { await lies(bei: t)?.tc }

        /// Timecode und genaue Zeit des Bildes, das bei `t` zu sehen ist
        func lies(bei t: Double) async -> (tc: Double, bild: Double)? {
            guard let (img, wirklich) = try? await gen.image(at: CMTime(seconds: t, preferredTimescale: 600)) else { return nil }
            let req = VNRecognizeTextRequest()
            req.recognitionLevel = .accurate
            req.usesLanguageCorrection = false
            let h = VNImageRequestHandler(cgImage: img, options: [:])
            try? h.perform([req])
            let treffer = (req.results ?? []).compactMap { o -> (Double, Double)? in
                guard let s = o.topCandidates(1).first?.string, let v = BildTimecode.lies(s, fps: fps) else { return nil }
                return (v, Double(o.boundingBox.minX + (1 - o.boundingBox.maxY)))    // klein = oben links
            }
            guard let v = treffer.min(by: { $0.1 < $1.1 })?.0 else { return nil }
            return (v, wirklich.seconds.isFinite ? wirklich.seconds : t)
        }
    }

    /// Schneller Vorab-Blick: läuft im Bild überhaupt ein Timecode mit? (drei Bilder über die Länge verteilt)
    static func laeuftMit(_ url: URL) async -> Bool {
        guard let leser = try? await Leser(url) else { return false }
        var treffer = 0
        for anteil in [0.1, 0.5, 0.9] where await leser.tc(bei: leser.dauer * anteil) != nil { treffer += 1 }
        return treffer >= 2
    }

    /// Ganze Datei lesen. Ergebnis: Anker an jedem Anfang eines Takes.
    static func scan(_ url: URL, schritt: Double = 2,
                     progress: @escaping @Sendable (Double) -> Void = { _ in },
                     cancelled: @escaping @Sendable () -> Bool = { false }) async throws -> [TCAnker] {
        let leser = try await Leser(url)
        let toleranz = 1.0                       // mehr Abweichung = Sprung (neuer Take)
        var anker: [TCAnker] = []
        var letzte: (t: Double, tc: Double)?     // letzter gelesener Wert, der zum aktuellen Anker passt
        var kandidat: (t: Double, tc: Double)?   // möglicher Sprung, wird mit dem nächsten Bild bestätigt
        func erwartet(_ a: TCAnker, _ t: Double) -> Double { a.tc + (t - a.datei) }

        var t = 0.0
        while t < leser.dauer {
            if cancelled() { throw CancellationError() }
            progress(min(1, t / leser.dauer))
            defer { t += schritt }
            guard let v = await leser.tc(bei: t) else { continue }
            guard let a = anker.last else {
                anker.append(TCAnker(datei: t, tc: v)); letzte = (t, v); continue
            }
            if abs(erwartet(a, t) - v) <= toleranz {
                letzte = (t, v); kandidat = nil; continue
            }
            // Abweichung: erst übernehmen, wenn das nächste Bild sie bestätigt (sonst Lesefehler)
            guard let k = kandidat, abs(k.tc + (t - k.t) - v) <= toleranz else { kandidat = (t, v); continue }
            // Sprungstelle zwischen letztem passendem Bild und dem Kandidaten genau suchen (auf ein Bild genau)
            var lo = letzte?.t ?? a.datei, hi = k.t
            let neu = TCAnker(datei: k.t, tc: k.tc)
            while hi - lo > 1 / leser.fps {
                let mitte = (lo + hi) / 2
                guard let w = await leser.tc(bei: mitte) else { break }
                if abs(erwartet(neu, mitte) - w) <= toleranz { hi = mitte } else { lo = mitte }
            }
            if let l = await leser.lies(bei: hi) {
                anker.append(TCAnker(datei: l.bild, tc: l.tc))        // Bild, mit dem der neue Take beginnt
            } else {
                anker.append(TCAnker(datei: hi, tc: erwartet(neu, hi)))
            }
            letzte = (t, v); kandidat = nil
        }
        progress(1)
        return anker
    }

    /// Für den Kommandozeilen-Test beim Bauen: `transkription --bildtimecode <film>`
    static func runCLI(_ args: [String]) -> Bool {
        guard let i = args.firstIndex(of: "--bildtimecode"), i + 1 < args.count else { return false }
        let url = URL(fileURLWithPath: args[i + 1])
        let sem = DispatchSemaphore(value: 0)
        var ergebnis: Result<[TCAnker], Error> = .success([])
        Task.detached {
            do { ergebnis = .success(try await scan(url)) } catch { ergebnis = .failure(error) }
            sem.signal()
        }
        sem.wait()
        switch ergebnis {
        case .success(let a):
            for x in a { print(String(format: "%.2f", x.datei) + " → " + TimeFormat.tc(x.tc, fps: 25)) }
            exit(a.isEmpty ? 3 : 0)
        case .failure(let e):
            FileHandle.standardError.write(Data("Fehler: \(e.localizedDescription)\n".utf8))
            exit(1)
        }
    }
}

public enum TranskriptionCLI {
    public static func run(_ args: [String]) -> Bool { BildTimecode.runCLI(args) }
}
