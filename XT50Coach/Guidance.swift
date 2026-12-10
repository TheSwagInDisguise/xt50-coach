import Foundation

enum CameraControl: String {
    case shutterDial, apertureRing, frontDial, rearDial, expCompDial, filmSimDial, qButton, shutterButton
    case autoLever, focusSelector, menuButton, flashLever
}

struct ControlStep: Identifiable {
    var id: String { title }
    let control: CameraControl
    let title: String
    let detail: String
    var link: ManualLink? = nil
}

/// Turns a recommendation into "where is it on the camera" steps.
/// Menu paths follow the X-T50 owner's manual; control positions on the drawing are approximate.
enum Guidance {
    /// Where the shutter speed dial goes for a recommendation; nil means T (exposures longer than a second).
    /// With flash it never starts faster than the 1/180 s sync speed.
    static func dialPosition(for r: Recommendation) -> Double? {
        guard r.shutter <= 1.01 else { return nil }
        if r.flash != nil { return Scales.dialShutters.filter { $0 >= r.shutter * 0.99 }.min() ?? r.shutter }
        return Scales.nearest(r.shutter, in: Scales.dialShutters)
    }

    /// How to focus for each kind of shot. Astro sets M earlier, with the manual-focus steps.
    /// Only controls the app has checked against the manual: the focus mode selector (S/C/M) and
    /// FACE/EYE DETECTION in the Q menu. AF mode and drive settings are left out (see DECISIONS.md).
    static func focusSteps(for shot: ShotType) -> [ControlStep] {
        switch shot {
        case .action:
            return [ControlStep(
                control: .focusSelector,
                title: "Focus mode selector → C",
                detail: "Front of the camera, beside the lens. In C the camera keeps refocusing while you half-press the shutter button, so a moving subject stays sharp: half-press, follow it, then press fully.",
                link: .autofocus)]
        case .portrait:
            return [
                ControlStep(
                    control: .focusSelector,
                    title: "Focus mode selector → S",
                    detail: "Front of the camera, beside the lens. S locks focus while you half-press the shutter button; a person standing still doesn't need more.",
                    link: .autofocus),
                ControlStep(
                    control: .qButton,
                    title: "Face/eye detection → on",
                    detail: "Press Q, highlight FACE/EYE DETECTION and turn it on, so the camera finds the face and focuses on the eye. With it on, the camera also meters for the face.",
                    link: .autofocus),
            ]
        case .landscape, .everyday, .lowLight, .night:
            return [ControlStep(
                control: .focusSelector,
                title: "Focus mode selector → S",
                detail: "Front of the camera, beside the lens. S focuses once and locks while you half-press the shutter button: right for subjects that stay put.",
                link: .autofocus)]
        case .astro:
            return []
        }
    }

    static func steps(for r: Recommendation, shot: ShotType, lens: Lens) -> [ControlStep] {
        var steps: [ControlStep] = []
        let longExposure = r.shutter > 1.01
        let tripod = shot == .night || shot == .astro

        steps.append(ControlStep(
            control: .autoLever,
            title: "Auto mode selector lever → P/S/A/M",
            detail: "The small lever by the shutter speed dial. At AUTO the camera ignores your dials, so move it off AUTO first.",
            link: .shootingMode))

        if let flash = r.flash {
            steps.append(ControlStep(
                control: .flashLever,
                title: "Raise the flash: ⚡ lever",
                detail: "Slide the flash pop-up lever on the top plate, at the left end of the viewfinder hump, to raise the built-in flash. If it never fires, check SET UP → USER SETTING → SOUND & FLASH is ON.",
                link: .flash))
            steps.append(ControlStep(
                control: .menuButton,
                title: "Shutter type → MECHANICAL SHUTTER",
                detail: "MENU/OK → SHOOTING SETTING → SHUTTER TYPE → MECHANICAL SHUTTER. The flash won't fire with the electronic shutter.",
                link: .shootingMenu))
            let comp = flash.compensation == 0 ? "±0" : String(format: "%+.0f", flash.compensation).replacingOccurrences(of: "-", with: "−")
            steps.append(ControlStep(
                control: .menuButton,
                title: "Flash → TTL · \(flash.mode)",
                detail: "MENU/OK → FLASH SETTING → FLASH FUNCTION SETTING (raise the flash first). Move between items with the focus stick and change them with the rear command dial: control mode TTL, flash mode \(flash.mode), compensation \(comp), sync 1ST CURTAIN. Press DISP/BACK to apply.",
                link: .flashSettings))
            if shot == .portrait {
                steps.append(ControlStep(
                    control: .menuButton,
                    title: "Red-eye removal → FLASH",
                    detail: "MENU/OK → FLASH SETTING → RED EYE REMOVAL → FLASH, so eyes don't glow red in flash portraits.",
                    link: .flashSettings))
            }
        }

        if shot == .astro {
            steps.append(ControlStep(
                control: .focusSelector,
                title: "Focus mode selector → M",
                detail: "Autofocus can't lock onto stars. The focus mode selector is on the front of the camera, beside the lens; switch it to M.",
                link: .manualFocus))
            steps.append(ControlStep(
                control: .rearDial,
                title: "Zoom in and focus on a bright star",
                detail: "Press the centre of the rear command dial to magnify, then turn the focus ring slowly until the star is the smallest, sharpest point. Press again to zoom back out. Don't knock the ring afterwards.",
                link: .manualFocus))
        }

        if r.ignoresMeter {
            steps.append(ControlStep(
                control: .expCompDial,
                title: "Exposure compensation dial → 0, then ignore the meter",
                detail: "Top plate, far right. Starlight is too faint for the meter, so the exposure scale will show underexposed. That's expected: judge from a test shot instead.",
                link: .exposureComp))
        } else {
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
                detail: "Top plate, far right. Keep it at 0 so the camera's exposure meter agrees with these settings." + biasNote,
                link: .exposureComp))
        }

        // Shutter speed
        let t = r.shutter
        let label = Scales.shutterLabel(t)
        if longExposure {
            steps.append(ControlStep(
                control: .shutterDial,
                title: "Shutter speed dial → T",
                detail: "Turn the shutter speed dial (top right) to T to set exposures longer than 1 second.",
                link: .shootingMode))
            steps.append(ControlStep(
                control: .rearDial,
                title: "Rear command dial → \(label)",
                detail: "In T, turn the rear command dial until the screen shows \(label).",
                link: .shootingMode))
        } else {
            let dial = dialPosition(for: r) ?? t
            let dialLabel = Scales.shutterLabel(dial)
            steps.append(ControlStep(
                control: .shutterDial,
                title: "Shutter speed dial → \(dialLabel)",
                detail: "Turn the shutter speed dial (top right) off A to \(dialLabel)." + (r.flash != nil ? " Don't go faster than 1/180 s with the flash." : ""),
                link: .shootingMode))
            if abs(log2(dial / t)) > 0.1 {
                steps.append(ControlStep(
                    control: .rearDial,
                    title: "Rear command dial → \(label)",
                    detail: "Fine-tune from \(dialLabel) to \(label): the rear command dial moves the shutter speed in ⅓-stop clicks either side of the dial setting.",
                    link: .shootingMode))
            }
        }

        // Aperture
        let f = Scales.apertureLabel(r.aperture)
        if lens.hasRing {
            steps.append(ControlStep(
                control: .apertureRing,
                title: "Aperture ring → \(f)",
                detail: "Turn the ring on the lens off A until the screen shows \(f). If your lens has an aperture switch (A ↔ aperture icon), slide it to manual first.",
                link: .shootingMode))
        } else {
            steps.append(ControlStep(
                control: .frontDial,
                title: "Front command dial → \(f)",
                detail: "\(lens.shortName) has no aperture ring: turn the front command dial (front of the grip, under the shutter button) until the screen shows \(f)." + (lens.isZoom ? " The widest aperture shrinks as you zoom in, so zoom first, then set it." : "") + " If the dial doesn't change it, set SET UP → BUTTON/DIAL SETTING → APERTURE SETTING to AUTO + MANUAL or MANUAL.",
                link: .shootingMode))
        }

        // ISO
        steps.append(ControlStep(
            control: .qButton,
            title: "ISO → \(r.iso)",
            detail: "Press Q (back, right of the screen), highlight ISO and turn the rear command dial to \(r.iso). Pick a number, not AUTO, so it stays put. Also in MENU/OK → SHOOTING SETTING → ISO.",
            link: .iso))

        if let metering = r.metering {
            steps.append(ControlStep(
                control: .qButton,
                title: "Metering → \(metering)",
                detail: "Q → PHOTOMETRY → \(metering.uppercased()). The X-T50 only uses this when FACE/EYE DETECTION and SUBJECT DETECTION are off (both are in the Q menu too).",
                link: .metering))
        }

        steps.append(contentsOf: focusSteps(for: shot))

        if tripod || longExposure {
            steps.append(ControlStep(
                control: .qButton,
                title: "Self-timer → 2 seconds",
                detail: "Q → SELF-TIMER → 2 SEC, so pressing the shutter button doesn't shake the tripod. Also in MENU/OK → SHOOTING SETTING → SELF-TIMER.",
                link: .shootingMenu))
        }
        if longExposure {
            steps.append(ControlStep(
                control: .menuButton,
                title: "Long exposure NR → ON",
                detail: "MENU/OK → IMAGE QUALITY SETTING → LONG EXPOSURE NR → ON. It cleans up speckled noise in long exposures; the camera needs a few extra seconds after each shot, so wait for it.",
                link: .qualityMenu))
        }

        // Film simulation
        let sim = shot.filmSim
        steps.append(ControlStep(
            control: .filmSimDial,
            title: "Film simulation (optional) → \(sim.name)",
            detail: "\(sim.why) The film simulation dial is on the top left."))

        if r.flash != nil {
            steps.append(ControlStep(
                control: .shutterButton,
                title: "Test shot and adjust",
                detail: "Wait for the flash to charge, then shoot. Subject too bright or too dark: change flash compensation in FLASH FUNCTION SETTING. Background too dark: use a slower shutter or a higher ISO. The exposure scale reads the room, not the flash, so it can show under."))
        } else if r.ignoresMeter {
            steps.append(ControlStep(
                control: .shutterButton,
                title: "Test shot and zoom in",
                detail: "Take a shot and magnify the stars on playback. Lines instead of dots: use a shorter shutter. Sky too dark: raise ISO a step. Soft everywhere: refocus on a star."))
        } else {
            steps.append(ControlStep(
                control: .shutterButton,
                title: "Half-press and check",
                detail: "Half-press the shutter button. The exposure scale in the viewfinder should sit near 0. Take a test shot and check the histogram — trust that over any meter."))
        }

        return steps
    }
}

// MARK: - Bracketing

/// One frame of a manual exposure bracket.
struct BracketFrame: Equatable {
    /// Stops brighter (+) or darker (−) than the suggestion.
    let offset: Double
    let shutter: Double
    let iso: Int
}

/// Manual bracketing for scenes with more contrast than one exposure can hold: the suggestion, then darker and
/// brighter frames made with the shutter speed only, so depth of field stays the same. Where the shutter runs out
/// (1/4000 s or 30 s) the ISO takes up the rest.
enum Bracketing {
    /// Spread between the darkest and brightest parts of the phone's frame (in stops) above which one exposure
    /// usually loses either the highlights or the shadows.
    static let highContrast = 8.0

    static func isHighContrast(_ stops: Double?) -> Bool { (stops ?? 0) >= highContrast }

    static func frames(for r: Recommendation, step: Double = 2) -> [BracketFrame] {
        [0, -step, step].map { offset in
            let wanted = r.shutter * pow(2, offset)
            var t = min(max(wanted, ExposureEngine.fastest), ExposureEngine.longest)
            var s = Double(r.iso) * wanted / t
            s = min(max(s, ExposureEngine.baseISO), ExposureEngine.maxISO)
            t = Double(r.iso) * wanted / s
            t = min(max(t, ExposureEngine.fastest), ExposureEngine.longest)
            return BracketFrame(offset: offset, shutter: Scales.nearest(t, in: Scales.shutters), iso: Scales.nearestISO(s))
        }
    }

    /// The bracket as a step: only for plans the camera's meter applies to (not flash, not stars).
    static func step(for r: Recommendation) -> ControlStep? {
        guard r.flash == nil, !r.ignoresMeter else { return nil }
        let f = frames(for: r)
        func describe(_ frame: BracketFrame) -> String {
            frame.iso == r.iso ? Scales.shutterLabel(frame.shutter)
                               : "\(Scales.shutterLabel(frame.shutter)) at ISO \(frame.iso)"
        }
        return ControlStep(
            control: .shutterDial,
            title: "Bracket: \(describe(f[0])), \(describe(f[1])), \(describe(f[2]))",
            detail: "High contrast: one exposure can't hold both the bright sky and the dark shadows. Take the shot as set, then one 2 stops darker for the highlights (\(describe(f[1]))) and one 2 stops brighter for the shadows (\(describe(f[2]))), changing only the shutter speed with the dial and the rear command dial. Keep the camera still, ideally on a tripod; pick the best frame later, or merge them in editing software.",
            link: .shootingMode)
    }
}
