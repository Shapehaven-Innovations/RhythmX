//  MoonDisc.swift
//  The app's glowing disc and the row of phase moons, shared by Today and the insight sheets.

import SwiftUI

/// A luminous disc in the page's colours with the phase's glow around it. `breath` runs from 0 (rest) to 1.
struct MoonDisc: View {
    let diameter: CGFloat
    let palette: AuraPalette
    var breath: Double = 0

    var body: some View {
        let glow = DS.Color.solid(palette.glow)
        let colors: [Color] = [DS.Color.solid(palette.discLight), DS.Color.solid(palette.discBody),
                               DS.Color.solid(RGB.mix(palette.discBody, palette.glow, 0.16))]
        let fill = RadialGradient(colors: colors, center: UnitPoint(x: 0.36, y: 0.28), startRadius: 0,
                                  endRadius: diameter * 0.78)
        let highlight = LinearGradient(colors: [CardSurface.highlight, .clear], startPoint: .top, endPoint: .center)
        Circle()
            .fill(fill)
            .overlay(Circle().strokeBorder(DS.Color.solid(palette.disc).opacity(0.7), lineWidth: 1.5))
            .overlay(Circle().strokeBorder(highlight, lineWidth: 1))
            .frame(width: diameter, height: diameter)
            .shadow(color: glow.opacity(0.30 + 0.12 * breath), radius: 26 + 8 * CGFloat(breath))
            .scaleEffect(1 + 0.03 * CGFloat(breath))
    }
}

/// The four phase moons, the current one lit (as on the launch screen).
struct PhaseMoonsRow: View {
    let active: Event.EventType?
    var spacing: CGFloat = 4

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(Event.EventType.allCases) { phase in
                MoonPhaseView(phase: phase.moonPhase, color: phase.defaultPhaseColor, isActive: phase == active, size: 16)
                    .opacity(active == nil || phase == active ? 1 : 0.6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(active.map { "Current phase: \($0.displayName)" } ?? "No current phase")
    }
}
