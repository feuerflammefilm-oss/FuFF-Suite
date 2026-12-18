import AppKit
import SwiftUI

/// Die Werkzeuge der FuFF Suite – in der Reihenfolge der Seitenleiste.
enum Tool: String, CaseIterable, Identifiable {
    case projekt, transcribe, convert, schnittliste, insertliste, akm, dialogliste

    var id: String { rawValue }

    var title: String {
        switch self {
        case .projekt: "Projekt"
        case .transcribe: "Transkription"
        case .convert: "Umwandlung"
        case .schnittliste: "Schnittliste"
        case .insertliste: "Insertliste"
        case .dialogliste: "Dialogliste"
        case .akm: "AKM-Liste"
        }
    }

    var subtitle: String {
        switch self {
        case .projekt: "Projektdaten und Personen – einmal erfasst, für alle Listen"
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
        case .projekt: "Tool-Projekt"
        case .transcribe: "Tool-Transcribe"
        case .convert: "Tool-Convert"
        case .schnittliste: "Tool-Schnittliste"
        case .insertliste: "Tool-Insertliste"
        case .dialogliste: "Tool-Dialogliste"
        case .akm: "Tool-AKMListe"
        }
    }

    /// Farbe des Ordner-Reiters im Symbol
    var farbe: Color {
        switch self {
        case .projekt: Color(red: 0.35, green: 0.33, blue: 0.30)
        case .transcribe: Color(red: 0.05, green: 0.60, blue: 0.65)
        case .convert: Color(red: 0.91, green: 0.31, blue: 0.12)
        case .schnittliste: Color(red: 0.96, green: 0.72, blue: 0.0)
        case .insertliste: Color(red: 0.66, green: 0.25, blue: 0.55)
        case .akm: Color(red: 0.11, green: 0.44, blue: 0.82)
        case .dialogliste: Color(red: 0.42, green: 0.67, blue: 0.23)
        }
    }

    /// Ersatz, falls das Symbol fehlt (z. B. beim Entwickeln mit `swift run`)
    var systemImage: String {
        switch self {
        case .projekt: "folder.fill"
        case .transcribe: "waveform"
        case .convert: "arrow.triangle.2.circlepath"
        case .schnittliste: "film"
        case .insertliste: "text.below.photo"
        case .dialogliste: "bubble.left.and.bubble.right"
        case .akm: "music.note.list"
        }
    }

    /// ⌃⌘1 … ⌃⌘7 (⌃⌘1 = Projekt)
    var shortcut: KeyEquivalent {
        KeyEquivalent(Character("\((Tool.allCases.firstIndex(of: self) ?? 0) + 1)"))
    }
}
