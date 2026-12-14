import CoreText
import SwiftUI
import UIKit

/// "Spec sheet" design language: aluminium and paper grounds, black ink, 1px rules,
/// square-cut panels, monospace for anything the camera itself would engrave, one signal orange.
enum Theme {
    // MARK: Colour tokens (light, dark)

    static let ground = dynamic(0xE6E6E3, 0x0D0D0C)      // sheet background (aluminium / graphite)
    static let paper = dynamic(0xF7F7F5, 0x181817)       // panels
    static let ink = dynamic(0x111111, 0xECECE8)         // text and rules
    static let inkMuted = dynamic(0x5C5C58, 0x9C9C96)
    static let rule = dynamic(0x111111, 0x3A3A37)        // 1px panel edges
    static let hairline = dynamic(0xC9C9C4, 0x2A2A28)    // quiet dividers
    static let grid = dynamic(0xDEDEDA, 0x232321)        // drafting grid
    static let construction = dynamic(0x8E99A6, 0x5D6876) // blue-grey pencil construction lines
    /// Fills for the active control, chips and buttons. Text on it is always `onSignal`.
    static let signal = Color(hex: 0xFF6A00)
    static let onSignal = Color(hex: 0x111111)
    /// Orange that stays readable as text on paper.
    static let signalText = dynamic(0xC24E00, 0xFF8A33)

    private static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }

    // MARK: Type

    /// JetBrains Mono (OFL, bundled) for readouts, labels and control names; falls back to SF Mono.
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        let name: String
        switch weight {
        case .bold, .heavy, .black, .semibold: name = "JetBrainsMono-Bold"
        case .medium: name = "JetBrainsMono-Medium"
        default: name = "JetBrainsMono-Regular"
        }
        return fontsRegistered ? .custom(name, size: size, relativeTo: style) : .system(size: size, weight: weight, design: .monospaced)
    }

    /// Small uppercase spec label, e.g. "APERTURE".
    static let label = mono(11, .medium, relativeTo: .caption2)

    private(set) static var fontsRegistered = false

    static func registerFonts() {
        guard !fontsRegistered else { return }
        let urls = ["JetBrainsMono-Regular", "JetBrainsMono-Medium", "JetBrainsMono-Bold"]
            .compactMap { Bundle.main.url(forResource: $0, withExtension: "ttf") }
        for url in urls {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        fontsRegistered = urls.count == 3
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(uiColor: UIColor(hex: hex))
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

// MARK: - Components

extension View {
    /// Square-cut panel with a 1px ink edge.
    func card() -> some View {
        padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.paper)
            .overlay(Rectangle().strokeBorder(Theme.rule, lineWidth: 1))
    }

    /// Spec-sheet section heading: uppercase mono with a heavy rule above.
    func specHeading() -> some View {
        font(Theme.mono(13, .bold, relativeTo: .headline))
            .textCase(.uppercase)
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 6)
            .overlay(alignment: .top) { Rectangle().fill(Theme.ink).frame(height: 2) }
    }
}

extension View {
    /// Lists (Settings, Manual, Journal…) as a spec sheet: square full-width groups of paper on the aluminium
    /// ground, mono ruled headings (see `SpecSection`), signal-orange controls.
    func specForm() -> some View {
        listStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(Theme.ground)
            .tint(Theme.signalText)
            .toggleStyle(SwitchToggleStyle(tint: Theme.signal))
            .pickerStyle(.menu)
    }
}

/// A list section in the spec-sheet style: paper rows with hairline dividers, a mono heading with a heavy rule,
/// and quiet footnotes. Drop-in for `Section` in lists styled with `specForm()`.
struct SpecSection<Content: View, Header: View, Footer: View>: View {
    private let content: Content
    private let header: Header?
    private let footer: Footer?

    init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header, @ViewBuilder footer: () -> Footer) {
        self.content = content()
        self.header = header()
        self.footer = footer()
    }

    fileprivate init(content: Content, header: Header?, footer: Footer?) {
        self.content = content
        self.header = header
        self.footer = footer
    }

    var body: some View {
        Section {
            content
                .font(Theme.mono(14, relativeTo: .body))
                .listRowBackground(Theme.paper)
                .listRowSeparatorTint(Theme.hairline)
        } header: {
            if let header {
                header
                    .font(Theme.mono(12, .bold, relativeTo: .footnote))
                    .textCase(.uppercase)
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 6)
                    .overlay(alignment: .top) { Rectangle().fill(Theme.ink).frame(height: 2) }
            }
        } footer: {
            if let footer {
                footer
                    .font(.footnote)
                    .foregroundStyle(Theme.inkMuted)
            }
        }
    }
}

extension SpecSection where Header == EmptyView, Footer == EmptyView {
    init(@ViewBuilder content: () -> Content) {
        self.init(content: content(), header: nil, footer: nil)
    }
}

extension SpecSection where Header == Text, Footer == EmptyView {
    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.init(content: content(), header: Text(title), footer: nil)
    }
}

extension SpecSection where Header == Text {
    init(_ title: String, @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.init(content: content(), header: Text(title), footer: footer())
    }
}

extension SpecSection where Header == EmptyView {
    init(@ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.init(content: content(), header: nil, footer: footer())
    }
}

extension SpecSection where Footer == EmptyView {
    init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header) {
        self.init(content: content(), header: header(), footer: nil)
    }
}

/// Primary action: signal-orange slab, black mono label.
struct SignalButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.mono(15, .bold))
            .textCase(.uppercase)
            .foregroundStyle(Theme.onSignal)
            .padding(.vertical, 13)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
            .background(Theme.signal.opacity(isEnabled ? 1 : 0.4))
            .overlay(Rectangle().fill(.black.opacity(configuration.isPressed ? 0.15 : 0)))
    }
}

/// Secondary action: outlined, mono label.
struct OutlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.mono(13, .medium))
            .textCase(.uppercase)
            .foregroundStyle(Theme.ink)
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .background(configuration.isPressed ? Theme.hairline : .clear)
            .overlay(Rectangle().strokeBorder(Theme.rule, lineWidth: 1))
    }
}

/// Square chip used for shot types and labels.
struct SpecChip: View {
    let title: String
    var icon: String? = nil
    var selected = false

    var body: some View {
        HStack(spacing: 5) {
            if let icon { Image(systemName: icon).font(.system(size: 11, weight: .semibold)) }
            Text(title)
        }
        .font(Theme.mono(12, selected ? .bold : .medium, relativeTo: .subheadline))
        .textCase(.uppercase)
        .foregroundStyle(selected ? Theme.onSignal : Theme.ink)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(selected ? Theme.signal : Theme.paper)
        .overlay(Rectangle().strokeBorder(selected ? Theme.signal : Theme.rule, lineWidth: 1))
    }
}

/// Small value tag, e.g. "f/2.8" in AI advice.
struct SpecTag: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Theme.mono(14, .bold).monospacedDigit())
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .overlay(Rectangle().strokeBorder(Theme.rule, lineWidth: 1))
    }
}

/// A teaching card in the coach sheet that starts folded to one line: the heading, a short summary in signal
/// orange and a chevron. Tap to open it. Keeps the sheet scannable when several cards apply.
struct FoldingCard<Content: View>: View {
    private let title: String
    private let summary: String
    private let content: () -> Content
    @State private var open = CameraManager.isDemo && UserDefaults.standard.bool(forKey: "demoExpanded")
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(title: String, summary: String, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.summary = summary
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(reduceMotion ? nil : .snappy) { open.toggle() }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(title)
                        .font(Theme.mono(13, .bold, relativeTo: .headline))
                        .textCase(.uppercase)
                        .foregroundStyle(Theme.ink)
                    Spacer(minLength: 8)
                    Text(summary)
                        .font(Theme.mono(12, .bold))
                        .foregroundStyle(Theme.signalText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .rotationEffect(.degrees(open ? 180 : 0))
                }
                .padding(.top, 6)
                .overlay(alignment: .top) { Rectangle().fill(Theme.ink).frame(height: 2) }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(title), \(summary)")
            .accessibilityHint(open ? "Folds the card" : "Opens the card")
            .accessibilityAddTraits(open ? [.isButton, .isSelected] : .isButton)

            if open {
                content()
                    .transition(.opacity)
            }
        }
        .card()
    }
}
