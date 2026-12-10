import SwiftUI

/// Long exposures with a neutral density filter: each stop of ND doubles the shutter time.
enum NDFilter {
    static let strengths: [Int] = [3, 6, 10]

    /// The shutter time with an ND of `stops`, in seconds (not snapped).
    static func shutter(base: Double, stops: Int) -> Double {
        base * pow(2, Double(stops))
    }

    /// Snapped to the X-T50's timed speeds when it fits, otherwise nil (longer than 30 s).
    static func settable(_ t: Double) -> Double? {
        t <= 30 * 1.06 ? Scales.nearest(t, in: Scales.shutters) : nil
    }

    /// Plain-language label for any duration, including those past 30 s.
    static func duration(_ t: Double) -> String {
        if let s = settable(t) { return Scales.shutterLabel(s) }
        if t < 120 { return String(format: "%.0fs", t) }
        return String(format: "%.0f min", t / 60)
    }

    static func effect(_ t: Double) -> String {
        switch t {
        case ..<(1.0 / 30): return "barely changes the look"
        case ..<0.5: return "water starts to streak"
        case ..<4: return "silky water"
        case ..<30: return "misty water, streaking clouds"
        default: return "glassy water, smooth sky"
        }
    }
}

/// Coach-sheet card for landscapes: what an ND filter does to the suggested shutter speed.
struct NDFilterCard: View {
    let shutter: Double
    let aperture: Double
    let iso: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Long exposure with an ND filter").specHeading()
            Text("A neutral density filter on the lens cuts the light without changing colour, so the shutter stays open longer and moving water or clouds blur. Keep \(Scales.apertureLabel(aperture)) and ISO \(iso); each stop of ND doubles the time. Use a tripod.")
                .font(.callout)
                .foregroundStyle(Theme.inkMuted)
            VStack(spacing: 0) {
                row(label: "No filter", t: shutter, bold: false)
                ForEach(NDFilter.strengths, id: \.self) { stops in
                    row(label: "ND \(stops) stops", t: NDFilter.shutter(base: shutter, stops: stops), bold: true)
                }
            }
            if NDFilter.shutter(base: shutter, stops: NDFilter.strengths.last ?? 10) > 30 {
                Text("Past 30 s is longer than the timed speeds: time it yourself, or close the aperture or use a weaker filter to stay within 30 s.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkMuted)
            }
        }
        .card()
    }

    private func row(label: String, t: Double, bold: Bool) -> some View {
        HStack(spacing: 10) {
            Text(label).frame(width: 110, alignment: .leading)
            Text(NDFilter.duration(t))
                .font(Theme.mono(14, .bold))
                .foregroundStyle(NDFilter.settable(t) == nil ? Theme.signalText : Theme.ink)
                .frame(width: 64, alignment: .leading)
            Text(NDFilter.effect(t))
                .foregroundStyle(Theme.inkMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(Theme.mono(11))
        .monospacedDigit()
        .padding(.vertical, 7)
        .overlay(alignment: .top) { Rectangle().fill(Theme.hairline).frame(height: 1) }
        .accessibilityElement(children: .combine)
    }
}
