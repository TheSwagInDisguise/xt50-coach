import SwiftUI

/// First-run walkthrough: four cards on how the app maps to the camera, then the lens question.
/// Reopened from Settings → Show the walkthrough.
struct WalkthroughView: View {
    /// Called when the user finishes or skips; the caller decides whether to ask for the lens next.
    let onFinish: () -> Void
    @State private var page = 0

    private static let count = 4

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(String(format: "%02d / %02d", page + 1, Self.count))
                    .font(Theme.mono(12, .bold))
                    .monospacedDigit()
                Spacer()
                Button("Skip", action: onFinish)
                    .font(Theme.mono(13, .medium))
                    .foregroundStyle(Theme.inkMuted)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)

            TabView(selection: $page) {
                card(title: "Lever off AUTO",
                     text: "The small auto mode selector lever sits by the shutter speed dial. At AUTO the X-T50 ignores your dials, so move it to P/S/A/M before you set anything.") {
                    CameraDiagram(highlight: .autoLever, showsLegend: false)
                }
                .tag(0)
                card(title: "The panel is the camera",
                     text: "Point the phone at your subject. The orange readout is what to set; the aperture ring, ISO and shutter speed dial below are turned to those values, just like the controls on top of the camera.") {
                    VStack(spacing: 16) {
                        HStack(alignment: .bottom, spacing: 8) {
                            DialView(dial: .iso, position: DialFace.iso.position(iso: 400), diameter: 110,
                                     caption: "ISO · Q MENU", note: "400")
                            DialView(dial: .shutter, position: 6, diameter: 140, caption: "SHUTTER DIAL", note: "1/125")
                        }
                        ApertureStrip(aperture: 5.6, widest: 2.8, hasRing: true)
                    }
                }
                .tag(1)
                card(title: "Tap for the steps",
                     text: "Tap the readout or any dial, or swipe the panel up, for numbered steps on a drawing of the X-T50 with the right control in orange. Tap the viewfinder to meter a particular spot.") {
                    VStack(spacing: 0) {
                        ForEach(Array(["Auto mode selector lever → P/S/A/M", "Shutter speed dial → 1/125",
                                       "Aperture ring → f/5.6", "ISO → 400"].enumerated()), id: \.offset) { i, title in
                            HStack(spacing: 10) {
                                Text(String(format: "%02d", i + 1))
                                    .font(Theme.mono(11, .bold))
                                    .frame(width: 26, height: 20)
                                    .foregroundStyle(i == 1 ? Theme.onSignal : Theme.ink)
                                    .background(i == 1 ? Theme.signal : .clear)
                                    .overlay(Rectangle().strokeBorder(i == 1 ? Theme.signal : Theme.rule, lineWidth: 1))
                                Text(title).font(Theme.mono(12, .bold)).lineLimit(1).minimumScaleFactor(0.7)
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 8)
                            .overlay(alignment: .top) { Rectangle().fill(Theme.hairline).frame(height: 1) }
                        }
                    }
                    .padding(12)
                    .background(Theme.paper)
                    .overlay(Rectangle().strokeBorder(Theme.rule, lineWidth: 1))
                }
                .tag(2)
                card(title: "Hold, then set the camera",
                     text: "Press Hold to freeze the reading. Lower the phone, set the dials on the X-T50 at your own pace, and press Hold again for a fresh reading.") {
                    HoldButton(locked: true).padding(.top, 20)
                }
                .tag(3)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            HStack(spacing: 6) {
                ForEach(0..<Self.count, id: \.self) { i in
                    Rectangle()
                        .fill(i == page ? Theme.signal : Theme.hairline)
                        .frame(width: i == page ? 22 : 8, height: 4)
                }
            }
            .padding(.bottom, 16)
            .accessibilityHidden(true)

            Button(page == Self.count - 1 ? "Choose your lens" : "Next") {
                if page == Self.count - 1 { onFinish() } else { withAnimation(.snappy) { page += 1 } }
            }
            .buttonStyle(SignalButtonStyle())
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
        .background(Theme.ground.ignoresSafeArea())
        .onAppear {
            if CameraManager.isDemo { page = min(max(UserDefaults.standard.integer(forKey: "demoWalkPage"), 0), Self.count - 1) }
        }
    }

    private func card<Art: View>(title: String, text: String, @ViewBuilder art: () -> Art) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                art()
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                Text(title).specHeading()
                Text(text)
                    .font(.body)
                    .foregroundStyle(Theme.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .scrollIndicators(.hidden)
    }
}
