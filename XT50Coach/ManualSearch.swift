import PDFKit
import SwiftUI

/// A quick reference of the controls on the drawing, written for this app; searchable alongside the manual.
struct ControlReference: Identifiable {
    let id: String
    let name: String
    let location: String
    let use: String
    let link: ManualLink

    static let all: [ControlReference] = [
        ControlReference(id: "shutterDial", name: "Shutter speed dial", location: "Top plate, right of the viewfinder",
                         use: "Sets the shutter speed in whole stops. A lets the camera choose; T unlocks long exposures, set with the rear command dial.",
                         link: .shootingMode),
        ControlReference(id: "apertureRing", name: "Aperture ring", location: "On the lens (XF lenses)",
                         use: "Sets the aperture (f-number). A lets the camera choose. Some lenses have an A ↔ aperture switch instead of an A mark.",
                         link: .shootingMode),
        ControlReference(id: "frontDial", name: "Front command dial", location: "Front of the grip, under the shutter button",
                         use: "Sets the aperture on lenses without an aperture ring (XC lenses), and other functions you assign to it.",
                         link: .buttonDialMenu),
        ControlReference(id: "rearDial", name: "Rear command dial", location: "Back, top right, under your thumb",
                         use: "Fine-tunes shutter speed in ⅓-stop steps, picks the time in T, and changes values in the Q menu. Press its centre to magnify for focusing.",
                         link: .manualFocus),
        ControlReference(id: "expComp", name: "Exposure compensation dial", location: "Top plate, far right",
                         use: "Makes auto exposures brighter or darker. Keep it at 0 while following this app.",
                         link: .exposureComp),
        ControlReference(id: "filmSim", name: "Film simulation dial", location: "Top plate, left",
                         use: "Chooses the colour look of JPEGs (PROVIA, Velvia, ASTIA, CLASSIC CHROME and others). RAW files keep all options open.",
                         link: .parts),
        ControlReference(id: "autoLever", name: "Auto mode selector lever", location: "Top plate, by the shutter speed dial",
                         use: "Switches between AUTO (the camera decides everything) and P/S/A/M, where your dials take effect.",
                         link: .shootingMode),
        ControlReference(id: "focusSelector", name: "Focus mode selector", location: "Front of the body, beside the lens",
                         use: "S focuses once for still subjects, C keeps focusing on moving ones, M is manual focus.",
                         link: .autofocus),
        ControlReference(id: "q", name: "Q button", location: "Back, right of the screen",
                         use: "Opens the quick menu: ISO, self-timer, image quality, metering (photometry), face and subject detection and more.",
                         link: .quickMenu),
        ControlReference(id: "menu", name: "MENU/OK button", location: "Back, right of the screen",
                         use: "Opens the full menus (SHOOTING SETTING, IMAGE QUALITY SETTING, SET UP…) and confirms choices.",
                         link: .shootingMenu),
        ControlReference(id: "lever", name: "Focus lever (focus stick)", location: "Back, above the Q button",
                         use: "Moves the focus point; also navigates menus.",
                         link: .autofocus),
        ControlReference(id: "flashLever", name: "Flash pop-up lever (⚡)", location: "Top plate, left end of the viewfinder hump",
                         use: "Raises the built-in flash. Set it up in MENU/OK → FLASH SETTING → FLASH FUNCTION SETTING. It syncs at 1/180 s or slower and won't fire with the electronic shutter.",
                         link: .flash),
        ControlReference(id: "shutterButton", name: "Shutter button", location: "Top of the grip",
                         use: "Half-press to focus and meter, press fully to take the picture.",
                         link: .parts),
    ]
}

struct PDFHit: Identifiable {
    let page: Int
    let before: String
    let match: String
    let after: String
    let count: Int
    var id: Int { page }
}

/// Text of the downloaded PDF, extracted once off the main thread and searched in memory.
@MainActor
final class ManualIndex: ObservableObject {
    @Published private(set) var pages: [String]?
    @Published private(set) var isIndexing = false

    func loadIfNeeded() {
        guard pages == nil, !isIndexing,
              FileManager.default.fileExists(atPath: ManualPDFStore.localURL.path) else { return }
        isIndexing = true
        Task.detached(priority: .userInitiated) {
            let texts = Self.extractText()
            await MainActor.run {
                self.pages = texts
                self.isIndexing = false
            }
        }
    }

    func reset() {
        pages = nil
    }

    nonisolated private static func extractText() -> [String] {
        guard let document = PDFDocument(url: ManualPDFStore.localURL) else { return [] }
        return (0..<document.pageCount).map { document.page(at: $0)?.string ?? "" }
    }

    func search(_ query: String, limit: Int = 40) -> [PDFHit] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let pages, q.count >= 2 else { return [] }
        var hits: [PDFHit] = []
        for (index, text) in pages.enumerated() {
            guard let range = text.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) else { continue }
            var count = 0
            var searchRange = text.startIndex..<text.endIndex
            while let r = text.range(of: q, options: [.caseInsensitive, .diacriticInsensitive], range: searchRange) {
                count += 1
                searchRange = r.upperBound..<text.endIndex
            }
            let start = text.index(range.lowerBound, offsetBy: -70, limitedBy: text.startIndex) ?? text.startIndex
            let end = text.index(range.upperBound, offsetBy: 110, limitedBy: text.endIndex) ?? text.endIndex
            func clean(_ s: Substring) -> String {
                s.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            }
            hits.append(PDFHit(page: index,
                               before: (start > text.startIndex ? "…" : "") + clean(text[start..<range.lowerBound]),
                               match: String(text[range]),
                               after: clean(text[range.upperBound..<end]) + (end < text.endIndex ? "…" : ""),
                               count: count))
            if hits.count >= limit { break }
        }
        return hits
    }
}

/// Search results shown in place of the manual screen's normal content.
struct ManualSearchResults: View {
    let query: String
    @ObservedObject var index: ManualIndex
    @ObservedObject var pdf: ManualPDFStore
    let open: (ManualLink) -> Void

    private func matches(_ fields: String...) -> Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return fields.contains { $0.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    var body: some View {
        let controls = ControlReference.all.filter { matches($0.name, $0.location, $0.use) }
        let checklist = SetupChecklist.items.filter { matches($0.title, $0.detail) }
        let hits = index.search(query)

        if !controls.isEmpty {
            SpecSection("Controls · \(controls.count)") {
                ForEach(controls) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.name).font(Theme.mono(13, .bold))
                        Text(item.location).font(Theme.mono(11)).foregroundStyle(Theme.signalText)
                        Text(item.use).font(.footnote).foregroundStyle(Theme.inkMuted)
                        Button("→ In the manual") { open(item.link) }
                            .buttonStyle(.borderless)
                            .font(Theme.mono(12, .medium))
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        if !checklist.isEmpty {
            SpecSection("Setup checklist · \(checklist.count)") {
                ForEach(checklist) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title).font(Theme.mono(13, .bold))
                        Text(item.detail).font(.footnote).foregroundStyle(Theme.inkMuted)
                        Button("→ In the manual") { open(item.link) }
                            .buttonStyle(.borderless)
                            .font(Theme.mono(12, .medium))
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        SpecSection(pdf.isDownloaded ? "Owner's manual (PDF) · \(hits.count)\(hits.count == 40 ? "+" : "") pages" : "Owner's manual (PDF)") {
            if !pdf.isDownloaded {
                Text("Download the PDF on the manual screen to search all of Fujifilm's manual here, even offline.")
                    .font(.footnote).foregroundStyle(Theme.inkMuted)
            } else if index.isIndexing || index.pages == nil {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Reading the manual…").font(Theme.mono(12))
                }
            } else if hits.isEmpty {
                Text(query.count < 2 ? "Type at least two letters." : "No matches in the manual.")
                    .font(.footnote).foregroundStyle(Theme.inkMuted)
            } else {
                ForEach(hits) { hit in
                    NavigationLink {
                        ManualPDFView(url: ManualPDFStore.localURL, page: hit.page, query: query)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("P. \(hit.page + 1)")
                                    .font(Theme.mono(11, .bold))
                                    .foregroundStyle(Theme.onSignal)
                                    .padding(.horizontal, 5).padding(.vertical, 1)
                                    .background(Theme.signal)
                                if hit.count > 1 {
                                    Text("\(hit.count) matches").font(Theme.mono(11)).foregroundStyle(Theme.inkMuted)
                                }
                            }
                            Text("\(hit.before)\(Text(hit.match).bold().foregroundColor(Theme.signalText))\(hit.after)")
                                .font(.footnote)
                                .lineLimit(4)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
    }
}
