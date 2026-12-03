import SwiftUI

/// Schematic top view of the X-T50 (not to scale) with one control highlighted.
struct CameraDiagram: View {
    let highlight: CameraControl?
    @State private var pulse = false

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack {
                // Body
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(uiColor: .systemGray5))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.4), lineWidth: 1))
                    .frame(width: size.width * 0.92, height: size.height * 0.40)
                    .position(x: size.width * 0.5, y: size.height * 0.45)

                // Viewfinder hump
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color(uiColor: .systemGray4))
                    .frame(width: size.width * 0.20, height: size.height * 0.14)
                    .overlay(Text("EVF").font(.system(size: 9)).foregroundStyle(.secondary))
                    .position(x: size.width * 0.45, y: size.height * 0.31)

                // Lens
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color(uiColor: .systemGray4))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.4), lineWidth: 1))
                    .frame(width: size.width * 0.26, height: size.height * 0.28)
                    .position(x: size.width * 0.45, y: size.height * 0.79)

                part(.apertureRing, "Aperture ring", x: 0.45, y: 0.76, w: 0.29, h: 0.05, circle: false,
                     lx: 0.17, ly: 0.76, size: size)
                part(.filmSimDial, "Film sim", x: 0.18, y: 0.43, w: 0.13, h: 0.13, circle: true,
                     lx: 0.18, ly: 0.57, size: size)
                part(.shutterDial, "Shutter", x: 0.68, y: 0.43, w: 0.15, h: 0.15, circle: true,
                     lx: 0.68, ly: 0.585, size: size)
                part(.expCompDial, "Exp. comp", x: 0.87, y: 0.42, w: 0.10, h: 0.10, circle: true,
                     lx: 0.87, ly: 0.545, size: size)
                part(.shutterButton, "Shutter btn", x: 0.81, y: 0.60, w: 0.045, h: 0.045, circle: true,
                     lx: 0.86, ly: 0.71, size: size)
                part(.frontDial, "Front dial", x: 0.65, y: 0.655, w: 0.07, h: 0.025, circle: false,
                     lx: 0.68, ly: 0.80, size: size)
                part(.rearDial, "Rear dial", x: 0.85, y: 0.25, w: 0.08, h: 0.03, circle: false,
                     lx: 0.85, ly: 0.17, size: size)
                part(.qButton, "Q", x: 0.71, y: 0.25, w: 0.04, h: 0.03, circle: false,
                     lx: 0.71, ly: 0.17, size: size)

                Text("BACK ↑").font(.system(size: 9)).foregroundStyle(.secondary)
                    .position(x: size.width * 0.12, y: size.height * 0.17)
                Text("Top view · schematic").font(.system(size: 9)).foregroundStyle(.secondary)
                    .position(x: size.width * 0.16, y: size.height * 0.95)
            }
        }
        .aspectRatio(1 / 0.75, contentMode: .fit)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { pulse = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Camera diagram")
    }

    @ViewBuilder
    private func part(_ control: CameraControl, _ label: String, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat,
                      circle: Bool, lx: CGFloat, ly: CGFloat, size: CGSize) -> some View {
        let on = control == highlight
        let pw = w * size.width
        let ph = h * size.width
        RoundedRectangle(cornerRadius: circle ? min(pw, ph) / 2 : 3)
            .fill(on ? Color.orange : Color(uiColor: .systemGray3))
            .overlay(RoundedRectangle(cornerRadius: circle ? min(pw, ph) / 2 : 3)
                .stroke(Color.primary.opacity(0.5), lineWidth: 1))
            .frame(width: pw, height: ph)
            .scaleEffect(on && pulse ? 1.15 : 1)
            .shadow(color: on ? .orange.opacity(0.8) : .clear, radius: on ? 6 : 0)
            .position(x: x * size.width, y: y * size.height)
        Text(label)
            .font(.system(size: 10, weight: on ? .bold : .regular))
            .foregroundStyle(on ? Color.orange : Color.secondary)
            .fixedSize()
            .position(x: lx * size.width, y: ly * size.height)
    }
}
