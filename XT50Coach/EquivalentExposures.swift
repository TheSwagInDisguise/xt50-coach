import SwiftUI

/// Aperture and shutter pairs that let in the same light as the suggestion at the same ISO.
struct EquivalentExposure: Equatable, Identifiable {
    let aperture: Double
    let shutter: Double
    let isSuggested: Bool
    let notes: [String]
    var id: Double { aperture }
}

enum EquivalentExposures {
    /// Full-stop apertures, as most lenses' ring clicks are labelled.
    static let fullStops: [Double] = [1.4, 2, 2.8, 4, 5.6, 8, 11, 16, 22]

    /// Each full-stop aperture the lens can reach, with the shutter speed that keeps the brightness,
    /// snapped to the X-T50's ⅓-stop speeds. Speeds outside 1/4000–30 s are left out.
    static func list(for rec: Recommendation, lens: Lens, shot: ShotType) -> [EquivalentExposure] {
        let widest = lens.settableApertures.first ?? lens.widest
        var apertures = fullStops.filter { $0 >= widest - 0.05 }
        if !apertures.contains(where: { abs($0 - rec.aperture) < 0.05 }) { apertures.append(rec.aperture) }
        apertures.sort()
        let handheld = 1.0 / (lens.focal * 1.5)
        return apertures.compactMap { n in
            let suggested = abs(n - rec.aperture) < 0.05
            let exact = rec.shutter * (n * n) / (rec.aperture * rec.aperture)
            guard exact >= 1.0 / 4000 * 0.9, exact <= 30 * 1.1 else { return nil }
            let t = suggested ? rec.shutter : Scales.nearest(exact, in: Scales.shutters)
            return EquivalentExposure(aperture: n, shutter: t, isSuggested: suggested,
                                      notes: notes(n: n, t: t, handheld: handheld, shot: shot))
        }
    }

    static func notes(n: Double, t: Double, handheld: Double, shot: ShotType) -> [String] {
        var notes: [String] = []
        if n <= 2.8 { notes.append("shallow focus") } else if n >= 8 && n <= 11 { notes.append("deep focus") }
        if n >= 16 { notes.append("deepest focus, slightly softer") }
        if t > handheld * 1.05 { notes.append("tripod") }
        else if shot == .action && t > 1.0 / 500 * 1.05 { notes.append("motion may blur") }
        else if t <= 1.0 / 1000 { notes.append("freezes motion") }
        return notes
    }
}

/// Coach-sheet card: the exposure triangle in practice.
struct EquivalentExposuresCard: View {
    let rec: Recommendation
    let lens: Lens
    let shot: ShotType

    var body: some View {
        let rows = EquivalentExposures.list(for: rec, lens: lens, shot: shot)
        VStack(alignment: .leading, spacing: 10) {
            Text("Same light, other choices").specHeading()
            Text("At ISO \(rec.iso), each of these gives the same brightness. Opening the aperture one stop lets you halve the shutter time; closing it one stop doubles it.")
                .font(.callout)
                .foregroundStyle(Theme.inkMuted)
            VStack(spacing: 0) {
                ForEach(rows) { row in
                    HStack(spacing: 10) {
                        Text(Scales.apertureLabel(row.aperture))
                            .frame(width: 58, alignment: .leading)
                        Text(Scales.shutterLabel(row.shutter))
                            .frame(width: 64, alignment: .leading)
                        Text(row.isSuggested ? "suggested" : row.notes.joined(separator: " · "))
                            .font(Theme.mono(11))
                            .foregroundStyle(row.isSuggested ? Theme.signalText : Theme.inkMuted)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .font(Theme.mono(14, row.isSuggested ? .bold : .regular))
                    .monospacedDigit()
                    .padding(.vertical, 7)
                    .overlay(alignment: .top) { Rectangle().fill(Theme.hairline).frame(height: 1) }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .card()
    }
}

/// Action shots: what's moving sets the shutter speed.
struct ActionSubjectPicker: View {
    @Binding var subjectID: String

    private var subject: ActionSubject { ActionSubject(rawValue: subjectID) ?? .sport }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("WHAT'S MOVING?").font(Theme.mono(11, .bold))
                Text("Freeze it at \(Scales.shutterLabel(subject.shutter)) or faster")
                    .font(Theme.mono(11))
                    .foregroundStyle(Theme.inkMuted)
            }
            Spacer(minLength: 8)
            Menu {
                Picker("What's moving", selection: $subjectID) {
                    ForEach(ActionSubject.allCases) { s in
                        Text("\(s.title) · \(Scales.shutterLabel(s.shutter))").tag(s.rawValue)
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(subject.title).multilineTextAlignment(.trailing)
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                }
                .font(Theme.mono(11, .bold))
                .padding(.horizontal, 8).padding(.vertical, 5)
                .overlay(Rectangle().strokeBorder(Theme.rule, lineWidth: 1))
            }
            .accessibilityLabel("What's moving")
            .accessibilityValue(subject.title)
        }
        .card()
    }
}
