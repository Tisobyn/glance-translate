import AppKit
import ComposableArchitecture
import SwiftUI

// MARK: - Small components

/// Scrollable result text that follows the newest words while they stream in.
struct StreamingText: View {
    let store: StoreOf<PopupFeature>
    let text: String
    let color: Color

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(RichText.display(text))
                        .font(.system(size: store.fontSize))
                        .lineSpacing(store.fontSize * 0.25)
                        .foregroundStyle(color)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Color.clear.frame(height: 1).id("end")
                }
            }
            .onChange(of: text) { _, _ in
                if store.isLoading { proxy.scrollTo("end", anchor: .bottom) }
            }
        }
    }
}

/// Bottom-right corner handle to resize the popup.
struct ResizeGrip: View {
    var onDrag: (_ ended: Bool) -> Void
    @State private var hover = false

    var body: some View {
        Canvas { ctx, size in
            for i in 0..<3 {
                let o = CGFloat(i) * 4 + 3
                var p = Path()
                p.move(to: CGPoint(x: size.width - o, y: size.height - 2))
                p.addLine(to: CGPoint(x: size.width - 2, y: size.height - o))
                ctx.stroke(p, with: .color(.primary.opacity(hover ? 0.55 : 0.28)), lineWidth: 1.2)
            }
        }
        .frame(width: 16, height: 16)
        .padding(3)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .onChanged { _ in onDrag(false) }
                .onEnded { _ in onDrag(true) }
        )
        .help("Drag to resize")
    }
}

/// Pill-shaped action button with a hover state.
struct ChipButton: View {
    let title: String
    let systemName: String
    let action: () -> Void
    @State private var hover = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: systemName).font(.system(size: 10, weight: .semibold))
                Text(title)
            }
            .lineLimit(1)
            .fixedSize()
            .font(.system(size: 11.5, weight: .medium))
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color.primary.opacity(hover && enabled ? 0.13 : 0.06)))
            .contentShape(Capsule())
            .opacity(enabled ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.12), value: hover)
    }
}

/// Left-to-right row that moves whole items to the next line when they don't fit.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = frames(width: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(width: bounds.width, subviews: subviews)) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                          proposal: ProposedViewSize(frame.size))
        }
    }

    private func frames(width: CGFloat, subviews: Subviews) -> [CGRect] {
        var origin = CGPoint.zero
        var rowHeight: CGFloat = 0
        return subviews.map { subview in
            let size = subview.sizeThatFits(.unspecified)
            // Half a point of slack so rounding can't push the last item down.
            if origin.x > 0, origin.x + size.width > width + 0.5 {
                origin = CGPoint(x: 0, y: origin.y + rowHeight + spacing)
                rowHeight = 0
            }
            let frame = CGRect(origin: origin, size: size)
            origin.x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            return frame
        }
    }
}

/// Shown over the popup while text or a file is dragged onto it.
struct DropHint: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(Color.accentColor.opacity(0.14))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
            )
            .overlay {
                Label("Drop text or a file to translate", systemImage: "square.and.arrow.down")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
            }
            .allowsHitTesting(false)
    }
}

/// Small round icon button.
struct IconButton: View {
    let systemName: String
    let help: String
    let action: () -> Void
    @State private var hover = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.primary.opacity(hover && enabled ? 0.1 : 0)))
                .contentShape(Circle())
                .foregroundStyle(enabled ? .secondary : .tertiary)
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { hover = $0 }
    }
}

/// Pulsing placeholder lines while the first result loads.
struct Skeleton: View {
    var width: CGFloat = 392
    var lines: Int = 3
    @State private var pulse = false

    private var fractions: [Double] {
        let pattern = [1.0, 0.92, 0.97, 0.85, 0.94, 0.78]
        return (0..<lines).map { $0 == lines - 1 ? 0.55 : pattern[$0 % pattern.count] }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(fractions.enumerated()), id: \.offset) { _, fraction in
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.primary.opacity(0.09))
                    .frame(width: max(40, width * fraction), height: 11)
            }
        }
        .opacity(pulse ? 0.4 : 1)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}

private struct HeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

/// Blurred background that also drags the popup when you press on any empty area.
final class DraggableEffectView: NSVisualEffectView {
    override var mouseDownCanMoveWindow: Bool { true }
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
}

struct VisualEffect: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = DraggableEffectView()
        v.material = .popover
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}


