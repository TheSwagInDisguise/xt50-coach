import Foundation

enum CameraControl: String {
    case shutterDial, apertureRing, frontDial, rearDial, expCompDial, filmSimDial, qButton, shutterButton
}

struct ControlStep: Identifiable {
    var id: String { title }
    let control: CameraControl
    let title: String
    let detail: String
}

/// Turns a recommendation into "where is it on the camera" steps.
/// Control locations are a best-effort guide — check your X-T50 manual if something doesn't match.
enum Guidance {
    static func steps(for r: Recommendation, shot: ShotType, lens: Lens) -> [ControlStep] {
        var steps: [ControlStep] = []

        let biasNote: String
        if abs(r.meterBias) >= 0.3 {
            let stops = String(format: "%+.1f", r.meterBias)
            biasNote = " With these settings the camera's exposure scale will read about \(stops). That's deliberate: it compensates for the tricky light."
        } else {
            biasNote = ""
        }
        steps.append(ControlStep(
            control: .expCompDial,
            title: "Exposure compensation dial → 0",
            detail: "Top plate, far right. Keep it at 0 so the camera's exposure meter agrees with these settings." + biasNote))

        // Shutter speed
        let t = r.shutter
        let label = Scales.shutterLabel(t)
        if t > 1.01 {
            steps.append(ControlStep(
                control: .shutterDial,
                title: "Shutter speed dial → T",
                detail: "Turn the shutter speed dial (top right) to T to set exposures longer than 1 second."))
            steps.append(ControlStep(
                control: .rearDial,
                title: "Rear command dial → \(label)",
                detail: "In T mode, turn the rear command dial until the screen shows \(label)."))
        } else {
            let dial = Scales.nearest(t, in: Scales.dialShutters)
            let dialLabel = Scales.shutterLabel(dial)
            steps.append(ControlStep(
                control: .shutterDial,
                title: "Shutter speed dial → \(dialLabel)",
                detail: "Turn the shutter speed dial (top right) off A to \(dialLabel)."))
            if abs(log2(dial / t)) > 0.1 {
                steps.append(ControlStep(
                    control: .rearDial,
                    title: "Rear command dial → \(label)",
                    detail: "Fine-tune from \(dialLabel) to \(label): the rear command dial moves the shutter speed in 1/3-stop clicks either side of the dial setting."))
            }
        }

        // Aperture
        let f = Scales.apertureLabel(r.aperture)
        if lens.hasRing {
            steps.append(ControlStep(
                control: .apertureRing,
                title: "Aperture ring → \(f)",
                detail: "Turn the ring on the lens off A until the screen shows \(f). If your lens has an aperture switch (A ↔ aperture icon), flip it to manual first."))
        } else {
            steps.append(ControlStep(
                control: .frontDial,
                title: "Front command dial → \(f)",
                detail: "Your lens has no aperture ring, so turn the front command dial until the screen shows \(f)."))
        }

        // ISO
        steps.append(ControlStep(
            control: .qButton,
            title: "ISO → \(r.iso)",
            detail: "Turn Auto ISO off and set ISO \(r.iso). Quickest way: press Q (back of the camera) and pick ISO. If you've assigned ISO to a command dial, use that instead."))

        if let metering = r.metering {
            steps.append(ControlStep(
                control: .qButton,
                title: "Metering → \(metering)",
                detail: "Press Q and choose Photometry (metering) → \(metering), so the camera measures the part of the scene that matters."))
        }

        // Film simulation
        let sim = shot.filmSim
        steps.append(ControlStep(
            control: .filmSimDial,
            title: "Film simulation (optional) → \(sim.name)",
            detail: "\(sim.why) The film simulation dial is on the top left."))

        steps.append(ControlStep(
            control: .shutterButton,
            title: "Half-press and check",
            detail: "Half-press the shutter button. The exposure scale in the viewfinder should sit near 0. Take a test shot and check the histogram — trust that over any meter."))

        return steps
    }
}
