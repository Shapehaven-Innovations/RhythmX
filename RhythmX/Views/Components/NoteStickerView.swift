//  NoteStickerView.swift

import SwiftUI

extension NoteSticker {
    var name: String {
        switch self {
        case .full: return "Full moon"
        case .crescent: return "Crescent moon"
        case .ring: return "Ring"
        case .waning: return "Waning moon"
        case .wave: return "Waves"
        case .glint: return "Star"
        }
    }
}

/// A note's sticker, always in the theme accent so it never reads as a phase.
struct NoteStickerView: View {
    let sticker: NoteSticker
    var size: CGFloat = 24

    var body: some View {
        Group {
            switch sticker {
            case .full: MoonPhaseView(phase: .full, color: DS.Color.accent, size: size)
            case .crescent: MoonPhaseView(phase: .crescent, color: DS.Color.accent, size: size)
            case .ring: MoonPhaseView(phase: .new, color: DS.Color.accent, size: size * 0.8)
            case .waning: MoonPhaseView(phase: .waning, color: DS.Color.accent, size: size)
            case .wave:
                StickerWaves().stroke(DS.Color.accent, style: StrokeStyle(lineWidth: max(1.2, size / 12), lineCap: .round))
            case .glint: StickerGlint().fill(DS.Color.accent)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct StickerWaves: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let inset = rect.insetBy(dx: rect.width * 0.08, dy: 0)
        let step = inset.width / 6
        for row in [0.28, 0.52, 0.76] {
            let y = rect.minY + rect.height * row
            path.move(to: CGPoint(x: inset.minX, y: y))
            for half in 0..<6 {
                let x = inset.minX + step * CGFloat(half)
                path.addQuadCurve(to: CGPoint(x: x + step, y: y),
                                  control: CGPoint(x: x + step / 2, y: y + rect.height * (half.isMultiple(of: 2) ? -0.16 : 0.16)))
            }
        }
        return path
    }
}

private struct StickerGlint: Shape {
    func path(in rect: CGRect) -> Path {
        AuraStarCanvas.glint(x: rect.midX, y: rect.midY, size: rect.width * 0.46)
    }
}
