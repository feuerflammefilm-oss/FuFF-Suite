import AppKit
import SwiftUI

/// Die Werkzeuge der FuFF Suite – in der Reihenfolge der Seitenleiste.
enum Tool: String, CaseIterable, Identifiable {
    case transcribe, convert, schnittliste, insertliste, dialogliste, akm

    var id: String { rawValue }

    var title: String {
        switch self {
        case .transcribe: "Transcribe"
        case .convert: "Convert"
        case .schnittliste: "Schnittliste"
        case .insertliste: "Insertliste"
        case .dialogliste: "Dialogliste"
        case .akm: "AKM-Liste"
        }
    }

    var subtitle: String {
        switch self {
        case .transcribe: "Audio & Video transkribieren"
        case .convert: "Audio & Video konvertieren"
        case .schnittliste: "ORF-Ausschnitt-Erfassung aus der EDL"
        case .insertliste: "Namens-, Titel- und Ortseinblendungen"
        case .dialogliste: "Text- und Dialogliste aus Transkript, EDL und Insertliste"
        case .akm: "ORF-Musikaufstellung aus der EDL"
        }
    }

    /// Name der Symbol-Datei im App-Paket (Resources/Tool-….png)
    var iconName: String {
        switch self {
        case .transcribe: "Tool-Transcribe"
        case .convert: "Tool-Convert"
        case .schnittliste: "Tool-Schnittliste"
        case .insertliste: "Tool-Insertliste"
        case .dialogliste: "Tool-Dialogliste"
        case .akm: "Tool-AKMListe"
        }
    }

    /// Ersatz, falls das Symbol fehlt (z. B. beim Entwickeln mit `swift run`)
    var systemImage: String {
        switch self {
        case .transcribe: "waveform"
        case .convert: "arrow.triangle.2.circlepath"
        case .schnittliste: "film.stack"
        case .insertliste: "textformat"
        case .dialogliste: "text.bubble"
        case .akm: "music.note.list"
        }
    }

    /// ⌃⌘1 … ⌃⌘6
    var shortcut: KeyEquivalent {
        KeyEquivalent(Character("\((Tool.allCases.firstIndex(of: self) ?? 0) + 1)"))
    }
}
