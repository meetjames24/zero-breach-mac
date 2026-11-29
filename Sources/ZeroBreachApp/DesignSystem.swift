import SwiftUI

// MARK: - Animated Ambient Window Background

struct AmbientWindowBackground: View {
    let isScanning: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: isScanning ? 1.0 / 30.0 : 1.0 / 8.0, paused: false)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let speed = isScanning ? 0.65 : 0.14
            let phase = t * speed

            ZStack {
                // Deep obsidian-slate base
                LinearGradient(
                    colors: [
                        Color(red: 0.055, green: 0.070, blue: 0.105),
                        Color(red: 0.045, green: 0.055, blue: 0.082),
                        Color(red: 0.060, green: 0.068, blue: 0.095)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                // Drifting Primary Teal / Cyan Aurora Orb
                RadialGradient(
                    colors: [
                        Color(red: 0.04, green: 0.68, blue: 0.72).opacity(isScanning ? 0.28 : 0.10),
                        Color(red: 0.04, green: 0.68, blue: 0.72).opacity(0.0)
                    ],
                    center: UnitPoint(
                        x: 0.25 + 0.22 * sin(phase),
                        y: 0.22 + 0.18 * cos(phase * 0.8)
                    ),
                    startRadius: 20,
                    endRadius: isScanning ? 520 : 420
                )

                // Drifting Cobalt / Indigo Orb
                RadialGradient(
                    colors: [
                        Color(red: 0.14, green: 0.36, blue: 0.92).opacity(isScanning ? 0.26 : 0.09),
                        Color(red: 0.14, green: 0.36, blue: 0.92).opacity(0.0)
                    ],
                    center: UnitPoint(
                        x: 0.78 + 0.18 * cos(phase * 0.9),
                        y: 0.72 + 0.20 * sin(phase * 0.7)
                    ),
                    startRadius: 20,
                    endRadius: isScanning ? 540 : 420
                )

                // Active Scan Pulse & Sweeping Radar Sheen
                if isScanning {
                    RadialGradient(
                        colors: [
                            Color(red: 0.10, green: 0.88, blue: 0.78).opacity(0.14 + 0.07 * sin(t * 2.4)),
                            Color.clear
                        ],
                        center: UnitPoint(
                            x: 0.5 + 0.35 * cos(phase * 1.3),
                            y: 0.45 + 0.25 * sin(phase * 1.1)
                        ),
                        startRadius: 10,
                        endRadius: 420
                    )

                    // Gentle vertical sweep wave
                    let sweepY = (sin(t * 1.1) + 1.0) * 0.5
                    LinearGradient(
                        colors: [
                            Color.clear,
                            Color.teal.opacity(0.07),
                            Color.cyan.opacity(0.11),
                            Color.teal.opacity(0.07),
                            Color.clear
                        ],
                        startPoint: UnitPoint(x: 0.5, y: max(0, sweepY - 0.18)),
                        endPoint: UnitPoint(x: 0.5, y: min(1, sweepY + 0.18))
                    )
                }
            }
            .animation(.easeInOut(duration: 0.8), value: isScanning)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Glass Card Surface

struct GlassCardModifier: ViewModifier {
    var accent: Color = .teal
    var cornerRadius: CGFloat = 16
    var tintOpacity: Double = 0.0
    var interactive: Bool = false
    var isSelected: Bool = false

    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(Color.white.opacity(isHovered && interactive ? 0.075 : 0.048))
                    if tintOpacity > 0 || isSelected {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(accent.opacity(isSelected ? 0.16 : tintOpacity))
                    }
                    // Subtle top-to-bottom specular sheen
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(isHovered && interactive ? 0.08 : 0.045),
                                    Color.clear
                                ],
                                startPoint: .top,
                                endPoint: .center
                            )
                        )
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                (isSelected || (isHovered && interactive))
                                    ? accent.opacity(isSelected ? 0.85 : 0.55)
                                    : Color.white.opacity(0.15),
                                (isSelected || (isHovered && interactive))
                                    ? accent.opacity(0.25)
                                    : Color.white.opacity(0.04)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: isSelected ? 1.5 : 1
                    )
            )
            .shadow(
                color: (isHovered && interactive)
                    ? accent.opacity(0.20)
                    : Color.black.opacity(0.22),
                radius: (isHovered && interactive) ? 16 : 8,
                x: 0,
                y: (isHovered && interactive) ? 6 : 3
            )
            .scaleEffect((isHovered && interactive) ? 1.014 : 1.0)
            .animation(.spring(response: 0.28, dampingFraction: 0.78), value: isHovered)
            .animation(.spring(response: 0.30, dampingFraction: 0.80), value: isSelected)
            .onHover { hovering in
                if interactive {
                    isHovered = hovering
                }
            }
    }
}

extension View {
    func glassCard(
        accent: Color = .teal,
        cornerRadius: CGFloat = 16,
        tintOpacity: Double = 0.0,
        interactive: Bool = false,
        isSelected: Bool = false
    ) -> some View {
        modifier(GlassCardModifier(
            accent: accent,
            cornerRadius: cornerRadius,
            tintOpacity: tintOpacity,
            interactive: interactive,
            isSelected: isSelected
        ))
    }
}

// MARK: - Hover Pill Button Style

struct GlowButtonStyle: ButtonStyle {
    var colors: [Color] = [Color(red: 0.05, green: 0.56, blue: 0.86), Color(red: 0.04, green: 0.68, blue: 0.66)]
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13.5, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 9)
            .background(
                LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                    .opacity(configuration.isPressed ? 0.82 : 1.0),
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.white.opacity(hovered ? 0.38 : 0.18), lineWidth: 1)
            )
            .shadow(color: colors.last!.opacity(hovered ? 0.45 : 0.22), radius: hovered ? 12 : 6, y: 3)
            .scaleEffect(configuration.isPressed ? 0.97 : (hovered ? 1.025 : 1.0))
            .animation(.spring(response: 0.25, dampingFraction: 0.75), value: hovered)
            .animation(.spring(response: 0.2, dampingFraction: 0.8), value: configuration.isPressed)
            .onHover { hovered = $0 }
    }
}
