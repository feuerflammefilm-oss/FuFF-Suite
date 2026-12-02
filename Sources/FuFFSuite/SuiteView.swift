import AppKit
import SwiftUI

/// Fenster der Suite: links die Werkzeugleiste, rechts das gewählte Werkzeug.
struct SuiteView: View {
    @EnvironmentObject var suite: Suite

    var body: some View {
        HStack(spacing: 0) {
            ToolRail()
            Divider()
            toolView
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .id(suite.active)
        }
    }

    @ViewBuilder private var toolView: some View {
        switch suite.active {
        case .transcribe: suite.transcribe.view
        case .convert: suite.convert.view
        case .schnittliste: suite.schnittliste.view
        case .insertliste: suite.insertliste.view
        case .dialogliste: suite.dialogliste.view
        case .akm: suite.akm.view
        }
    }
}

private struct ToolRail: View {
    @EnvironmentObject var suite: Suite

    var body: some View {
        VStack(spacing: 6) {
            ForEach(Tool.allCases) { tool in
                ToolButton(tool: tool, selected: suite.active == tool) { suite.active = tool }
            }
            Spacer()
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 6)
        .frame(width: 84)
        .background(.bar)
    }
}

private struct ToolButton: View {
    let tool: Tool
    let selected: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                icon
                    .frame(width: 40, height: 40)
                Text(tool.title)
                    .font(.caption)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(selected ? Color.accentColor.opacity(0.22) : hover ? Color.primary.opacity(0.07) : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help("\(tool.title) – \(tool.subtitle) (⌃⌘\(String(tool.shortcut.character)))")
    }

    @ViewBuilder private var icon: some View {
        if let image = NSImage(named: tool.iconName) {
            Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
        } else {
            Image(systemName: tool.systemImage)
                .font(.system(size: 24))
                .foregroundStyle(selected ? Color.accentColor : .secondary)
        }
    }
}
