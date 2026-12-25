import SwiftUI
import TrackpadCore

/// Small bar that takes the place of the map during a slide, so it does not cover what is behind.
struct CompactView: View {
    @ObservedObject var levels: MapLevels
    let zone: Zone
    let seekDirection: Int
    let canSeek: Bool

    static let size = CGSize(width: 270, height: 48)

    var body: some View {
        HStack(spacing: 12) {
            if zone == .seek, !canSeek {
                Image(systemName: "lock.fill")
                Text(L("Allow it in Settings", "Consentilo nelle impostazioni"))
                    .font(.system(size: 13, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
            } else if zone == .seek {
                Image(systemName: "backward.fill").foregroundStyle(tint(seekDirection < 0))
                Text(seekDirection < 0 ? L("Back", "Indietro") : L("Forward", "Avanti"))
                    .frame(maxWidth: .infinity)
                Image(systemName: "forward.fill").foregroundStyle(tint(seekDirection > 0))
            } else {
                Image(systemName: levels.symbol(for: zone)).frame(width: 24)
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.16))
                    // Moved rather than resized: it changes the drawing but not the layout.
                    GeometryReader { proxy in
                        Capsule().fill(MapView.accent)
                            .offset(x: -proxy.size.width * (1 - levels.fraction(for: zone)))
                    }
                    .clipShape(Capsule())
                }
                .frame(height: 8)
                Text(levels.text(for: zone, unavailable: "—")).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                    .frame(width: 50, alignment: .trailing)
            }
        }
        .font(.system(size: 15, weight: .semibold))
        .padding(.horizontal, 18)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Capsule().fill(Color(white: 0.09).opacity(0.94))
            .shadow(color: .black.opacity(0.35), radius: 12, y: 5))
        .overlay(Capsule().strokeBorder(.white.opacity(0.14)))
    }

    private func tint(_ isActive: Bool) -> Color {
        isActive ? MapView.accent : .white.opacity(0.35)
    }
}
