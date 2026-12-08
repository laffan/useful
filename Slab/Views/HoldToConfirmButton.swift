import SwiftUI

/// A round button that runs its action only after being held down for the
/// whole hold duration. A ring fills while it is held; letting go early
/// resets it.
struct HoldToConfirmButton: View {
    let title: String
    let systemImage: String
    var size: CGFloat = 280
    var holdDuration: Double = 5
    let action: () -> Void

    @State private var progress: Double = 0
    @State private var isHolding = false

    private var ringWidth: CGFloat { max(8, size * 0.05) }

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.accentColor.opacity(isHolding ? 0.18 : 0.1))
            Circle()
                .stroke(Color.accentColor.opacity(0.2), lineWidth: ringWidth)
                .padding(ringWidth / 2)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(Color.accentColor, style: StrokeStyle(lineWidth: ringWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(ringWidth / 2)
            VStack(spacing: size * 0.05) {
                Image(systemName: systemImage)
                    .font(.system(size: size * 0.2, weight: .semibold))
                Text(isHolding ? "Keep holding" : title)
                    .font(size >= 240 ? Font.title2.weight(.semibold) : Font.headline)
            }
            .foregroundStyle(Color.accentColor)
        }
        .frame(width: size, height: size)
        .scaleEffect(isHolding ? 0.96 : 1)
        .animation(.spring(duration: 0.3), value: isHolding)
        .contentShape(Circle())
        .onLongPressGesture(minimumDuration: holdDuration, maximumDistance: 40) {
            isHolding = false
            progress = 0
            action()
        } onPressingChanged: { pressing in
            isHolding = pressing
            if pressing {
                withAnimation(.linear(duration: holdDuration)) { progress = 1 }
            } else {
                withAnimation(.easeOut(duration: 0.3)) { progress = 0 }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint("Press and hold for \(Int(holdDuration)) seconds.")
        .accessibilityAddTraits(.isButton)
    }
}
