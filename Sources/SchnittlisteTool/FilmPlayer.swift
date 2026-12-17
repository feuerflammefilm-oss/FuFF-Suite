import AppKit
import AVFoundation
import AVKit
import CoreMedia
import SwiftUI

/// Spielt den fertigen Film ab und meldet die aktuelle Position.
@MainActor
final class FilmPlayer: ObservableObject {
    let player = AVPlayer()
    /// Position in Sekunden ab Filmanfang
    @Published private(set) var seconds: Double = 0
    @Published private(set) var isPlaying = false
    /// Aktuelles Abspieltempo inkl. Richtung (0 = steht, -2 = doppelt rückwärts …)
    @Published private(set) var rate: Float = 0
    /// Abspieltempo (1, 2, 10)
    @Published var speed: Float = 1 {
        didSet { if isPlaying { player.rate = speed } }
    }
    @Published private(set) var url: URL?

    private var observer: Any?

    init() {
        player.automaticallyWaitsToMinimizeStalling = false
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 25), queue: .main) { [weak self] t in
            MainActor.assumeIsolated {
                guard let self else { return }
                let s = t.seconds
                if s.isFinite, abs(s - self.seconds) > 0.0001 { self.seconds = s }
                let playing = self.player.rate != 0
                if playing != self.isPlaying { self.isPlaying = playing }
                if self.player.rate != self.rate { self.rate = self.player.rate }
            }
        }
    }

    struct Info {
        var durationSeconds: Double
        var fps: Int?
        /// Timecode des ersten Bildes in Frames (bei der angegebenen Bildrate), falls die Datei einen hat
        var startFrames: Int?
    }

    /// Lädt den Film und liest Länge, Bildrate und Start-Timecode.
    func load(_ url: URL, fps: Int) async throws -> Info {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration)
        let video = try await asset.loadTracks(withMediaType: .video).first
        var rate: Int?
        if let video {
            let r = try await video.load(.nominalFrameRate)
            if r > 0 { rate = Int(r.rounded()) }
        }
        let tc = await Self.startTimecode(asset, fps: rate ?? fps)
        self.url = url
        player.replaceCurrentItem(with: AVPlayerItem(asset: asset))
        seconds = 0
        return Info(durationSeconds: duration.seconds, fps: rate, startFrames: tc)
    }

    func unload() {
        player.pause()
        player.replaceCurrentItem(with: nil)
        url = nil
        seconds = 0
    }

    func togglePlay() {
        if player.rate != 0 {
            player.pause()
        } else {
            player.rate = speed
        }
    }

    func pause() { player.pause() }

    func seek(seconds s: Double) {
        let t = CMTime(seconds: max(0, s), preferredTimescale: 600)
        player.seek(to: t, toleranceBefore: .zero, toleranceAfter: .zero)
        seconds = max(0, s)
    }

    func step(seconds d: Double) { seek(seconds: seconds + d) }

    /// Genau auf ein Bild springen (Bild `frame` ab Filmanfang) und es zeigen.
    func seek(frame: Int, fps: Int) {
        guard fps > 0 else { return }
        // ein Zehntel Bild hinein, damit sicher dieses Bild und nicht das davor gezeigt wird
        seek(seconds: (Double(frame) + 0.1) / Double(fps))
    }

    /// J K L wie am Schnittplatz: L spielt vorwärts, nochmal L = schneller (2×, 4×, 8×),
    /// J ebenso rückwärts, K hält an.
    func shuttle(vorwaerts: Bool) {
        guard let item = player.currentItem else { return }
        let r = player.rate
        // Stufen 1×, 2×, 10× – wie die Tempo-Wahl
        let stufe: (Float) -> Float = { abs($0) >= 2 ? 10 : (abs($0) >= 1 ? 2 : 1) }
        var neu: Float = vorwaerts ? (r > 0 ? stufe(r) : 1) : (r < 0 ? -stufe(r) : -1)
        if neu < 0 && !item.canPlayReverse { player.pause(); step(seconds: -1); return }
        if neu > 2 && !item.canPlayFastForward { neu = 2 }
        if neu < -1 && !item.canPlayFastReverse { neu = -1 }
        player.rate = neu
    }

    // MARK: - Timecode-Spur lesen

    /// Liest den Start-Timecode aus einer Timecode-Spur (tmcd), z. B. bei ProRes-MOV aus Premiere.
    nonisolated static func startTimecode(_ asset: AVURLAsset, fps: Int) async -> Int? {
        guard let track = try? await asset.loadTracks(withMediaType: .timecode).first,
              let reader = try? AVAssetReader(asset: asset) else { return nil }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        guard reader.canAdd(output) else { return nil }
        reader.add(output)
        guard reader.startReading() else { return nil }
        defer { reader.cancelReading() }
        guard let sample = output.copyNextSampleBuffer(),
              let block = CMSampleBufferGetDataBuffer(sample),
              let desc = CMSampleBufferGetFormatDescription(sample) else { return nil }

        var length = 0
        var pointer: UnsafeMutablePointer<CChar>?
        guard CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil,
                                          totalLengthOut: &length, dataPointerOut: &pointer) == noErr,
              let pointer else { return nil }
        let raw = UnsafeRawPointer(pointer)
        let frameNumber: Int
        switch CMFormatDescriptionGetMediaSubType(desc) {
        case kCMTimeCodeFormatType_TimeCode32 where length >= 4:
            frameNumber = Int(UInt32(bigEndian: raw.loadUnaligned(as: UInt32.self)))
        case kCMTimeCodeFormatType_TimeCode64 where length >= 8:
            frameNumber = Int(UInt64(bigEndian: raw.loadUnaligned(as: UInt64.self)))
        default:
            return nil
        }
        let quanta = Int(CMTimeCodeFormatDescriptionGetFrameQuanta(desc))
        guard quanta > 0 else { return frameNumber }
        return quanta == fps ? frameNumber : frameNumber * fps / quanta
    }
}

/// Videobild mit den Bedienelementen des Systems.
struct PlayerView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let v = AVPlayerView()
        v.player = player
        v.controlsStyle = .inline
        v.showsFrameSteppingButtons = true
        v.videoGravity = .resizeAspect
        return v
    }

    func updateNSView(_ v: AVPlayerView, context: Context) {
        if v.player !== player { v.player = player }
    }
}
