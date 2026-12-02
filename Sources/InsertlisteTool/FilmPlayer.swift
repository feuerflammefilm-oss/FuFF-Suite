import FuFFCore
import AppKit
import AVFoundation
import AVKit
import CoreMedia
import SwiftUI

/// Spielt den Film ab und meldet die aktuelle Position (Sekunden ab dem ersten Bild der Datei).
@MainActor
final class FilmPlayer: ObservableObject {
    let player = AVPlayer()
    @Published private(set) var seconds: Double = 0
    @Published private(set) var isPlaying = false
    /// Aktuelles Abspieltempo inkl. Richtung (0 = steht, -2 = doppelt rückwärts …)
    @Published private(set) var rate: Float = 0
    @Published private(set) var url: URL?
    @Published private(set) var dauer: Double = 0

    private var observer: Any?

    init() {
        player.automaticallyWaitsToMinimizeStalling = false
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 25), queue: .main) { [weak self] t in
            Task { @MainActor in self?.tick(t) }
        }
    }

    private func tick(_ t: CMTime) {
        let s = t.seconds
        if s.isFinite, abs(s - seconds) > 0.0001 { seconds = s }
        let playing = player.rate != 0
        if playing != isPlaying { isPlaying = playing }
        if player.rate != rate { rate = player.rate }
    }

    struct Info {
        var dauer: Double
        var fps: Double?
        /// Timecode des ersten Bildes in Frames, falls die Datei eine Timecode-Spur hat
        var startFrames: Int?
    }

    static let videoExtensions: Set<String> = ["mov", "mp4", "m4v", "mxf", "avi", "mkv", "mpg", "mpeg", "mts", "m2ts"]

    func load(_ url: URL) async throws -> Info {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration)
        var fps: Double?
        if let video = try await asset.loadTracks(withMediaType: .video).first {
            let r = try await video.load(.nominalFrameRate)
            if r > 0 { fps = Double(r) }
        }
        let nominal = Int((fps ?? 25).rounded())
        let tc = await Self.startTimecode(asset, fps: nominal)
        self.url = url
        player.replaceCurrentItem(with: AVPlayerItem(asset: asset))
        seconds = 0
        dauer = duration.seconds.isFinite ? duration.seconds : 0
        return Info(dauer: dauer, fps: fps, startFrames: tc)
    }

    func unload() {
        player.pause()
        player.replaceCurrentItem(with: nil)
        url = nil
        seconds = 0
        dauer = 0
    }

    func togglePlay() {
        guard url != nil else { return }
        if player.rate != 0 { player.pause() } else { player.rate = 1 }
    }

    func pause() { player.pause() }

    func seek(seconds s: Double) {
        guard url != nil else { return }
        let target = max(0, dauer > 0 ? min(s, dauer) : s)
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        seconds = target
    }

    func step(seconds d: Double) { seek(seconds: seconds + d) }

    /// J K L wie am Schnittplatz: L spielt vorwärts, nochmal L = schneller (2×, 4×, 8×),
    /// J ebenso rückwärts, K hält an.
    func shuttle(vorwaerts: Bool) {
        guard let item = player.currentItem else { return }
        let r = player.rate
        var neu: Float = vorwaerts ? (r > 0 ? min(r * 2, 8) : 1) : (r < 0 ? max(r * 2, -8) : -1)
        if neu < 0 && !item.canPlayReverse { player.pause(); step(seconds: -1); return }
        if neu > 2 && !item.canPlayFastForward { neu = 2 }
        if neu < -1 && !item.canPlayFastReverse { neu = -1 }
        player.rate = neu
    }

    func step(frames n: Int) {
        guard let item = player.currentItem else { return }
        player.pause()
        item.step(byCount: n)
        let s = item.currentTime().seconds
        if s.isFinite { seconds = s }
    }

    // MARK: - Timecode-Spur lesen

    /// Liest den Start-Timecode aus einer Timecode-Spur (tmcd), z. B. bei ProRes-MOV aus Premiere oder Avid.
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
