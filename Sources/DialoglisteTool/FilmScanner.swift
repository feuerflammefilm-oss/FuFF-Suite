import AVFoundation
import CoreGraphics
import Foundation
import Vision

/// Ein im Bild erkannter Text mit Zeitbereich (Sekunden ab Filmbeginn = Beginn der Filmdatei).
struct Einblendung: Codable, Hashable {
    var von: Double
    var bis: Double
    var text: String
}

/// Liest Texte im Filmbild – lokal mit Apples Texterkennung (Vision), nichts verlässt den Mac.
/// Gedacht für Bauchbinden: Namen werden später mit der Insertliste abgeglichen.
enum FilmScanner {
    static let filmEndungen: Set<String> = ["mov", "mp4", "m4v", "mxf", "avi", "mkv"]

    static func scan(_ url: URL, step: Double = 2.0,
                     progress: @escaping @Sendable (Double) -> Void,
                     cancelled: @escaping @Sendable () -> Bool) async throws -> [Einblendung] {
        let asset = AVURLAsset(url: url)
        let dur = try await asset.load(.duration).seconds
        guard dur.isFinite, dur > 0 else { throw TranscriptError.format("Film nicht lesbar: \(url.lastPathComponent)") }
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: 1920, height: 1080)
        let tol = CMTime(seconds: 0.4, preferredTimescale: 600)
        gen.requestedTimeToleranceBefore = tol
        gen.requestedTimeToleranceAfter = tol
        var frames: [(Double, [String])] = []
        var t = 0.0
        while t < dur {
            if cancelled() { throw CancellationError() }
            if let (img, _) = try? await gen.image(at: CMTime(seconds: t, preferredTimescale: 600)) {
                frames.append((t, recognize(img)))
            }
            progress(min(1, t / dur))
            t += step
        }
        return merge(frames, step: step)
    }

    static func recognize(_ img: CGImage) -> [String] {
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = .accurate
        req.usesLanguageCorrection = false
        req.recognitionLanguages = ["de-DE", "en-US"]
        req.minimumTextHeight = 0.02
        let h = VNImageRequestHandler(cgImage: img, options: [:])
        try? h.perform([req])
        return (req.results ?? []).compactMap { $0.topCandidates(1).first }
            .filter { $0.confidence >= 0.4 }
            .map { $0.string.trimmingCharacters(in: .whitespaces) }
            .filter { $0.count >= 3 }
    }

    /// Gleiche Textzeile in aufeinanderfolgenden Bildern → ein Zeitbereich.
    static func merge(_ frames: [(Double, [String])], step: Double) -> [Einblendung] {
        var open: [String: Einblendung] = [:]
        var done: [Einblendung] = []
        for (t, lines) in frames {
            let keys = Set(lines)
            for (k, e) in open where !keys.contains(k) && t - e.bis > step * 1.5 {
                done.append(e); open[k] = nil
            }
            for l in keys {
                if var e = open[l] { e.bis = t + step; open[l] = e } else { open[l] = Einblendung(von: t, bis: t + step, text: l) }
            }
        }
        done += open.values
        return done.sorted { ($0.von, $0.text) < ($1.von, $1.text) }
    }

    /// Für den Kommandozeilen-Test: synchron scannen.
    static func scanSync(_ url: URL) throws -> [Einblendung] {
        let sem = DispatchSemaphore(value: 0)
        var result: Result<[Einblendung], Error> = .success([])
        Task.detached {
            do { result = .success(try await scan(url, progress: { _ in }, cancelled: { false })) }
            catch { result = .failure(error) }
            sem.signal()
        }
        sem.wait()
        return try result.get()
    }
}
