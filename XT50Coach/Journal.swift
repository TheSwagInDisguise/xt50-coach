import PhotosUI
import SwiftUI

// MARK: - Model and storage

/// One Hold: what the app suggested, for what, when, and what the phone saw. Optionally paired afterwards with the
/// X-T50 photo taken of the same scene.
struct JournalEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var ev: Double
    var shot: String
    var lens: String
    var aperture: Double
    var shutter: Double
    var iso: Int
    var flash: String?
    var spot: Bool
    var paired: PairedPhoto?

    struct PairedPhoto: Codable, Equatable {
        var title: String
        var aperture: Double
        var shutter: Double
        var iso: Double
        /// Stops the photo came out over (+) or under (−).
        var error: Double
        var date: Date?
    }

    var shotType: ShotType? { ShotType(rawValue: shot) }
    var settingsTitle: String {
        "\(Scales.apertureLabel(aperture)) · \(Scales.shutterLabel(shutter)) · ISO \(iso)"
    }

    /// How far the photo's settings were from the suggestion, in stops (+ = brighter settings than suggested).
    var settingsDifference: Double? {
        guard let p = paired else { return nil }
        return ExposureEngine.stops((n: p.aperture, t: p.shutter, iso: p.iso),
                                    vs: (n: aperture, t: shutter, iso: Double(iso)))
    }
}

enum Journal {
    /// Suggested entry for a photo: the latest one saved before it was taken (a minute of slack for the camera's
    /// clock), within 12 hours.
    static func entry(for photoDate: Date, in entries: [JournalEntry]) -> JournalEntry? {
        entries
            .filter { $0.date <= photoDate.addingTimeInterval(60) && photoDate.timeIntervalSince($0.date) < 12 * 3600 }
            .max { $0.date < $1.date }
    }
}

@MainActor
final class JournalStore: ObservableObject {
    static let shared = JournalStore()

    @Published private(set) var entries: [JournalEntry] = []

    private let dir: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Journal", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()
    private var indexURL: URL { dir.appendingPathComponent("entries.json") }

    private init() {
        if let data = try? Data(contentsOf: indexURL),
           let stored = try? JSONDecoder().decode([JournalEntry].self, from: data) {
            entries = stored
        }
    }

    func add(_ entry: JournalEntry, snapshot: Data?) {
        if let snapshot { try? snapshot.write(to: imageURL(entry.id), options: .atomic) }
        entries.insert(entry, at: 0)
        save()
    }

    func update(_ entry: JournalEntry, photo: Data? = nil) {
        guard let i = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        entries[i] = entry
        if let photo { try? photo.write(to: photoURL(entry.id), options: .atomic) }
        save()
    }

    func remove(_ ids: [UUID]) {
        for id in ids {
            try? FileManager.default.removeItem(at: imageURL(id))
            try? FileManager.default.removeItem(at: photoURL(id))
        }
        entries.removeAll { ids.contains($0.id) }
        save()
    }

    func snapshot(_ entry: JournalEntry) -> UIImage? { UIImage(contentsOfFile: imageURL(entry.id).path) }
    func photo(_ entry: JournalEntry) -> UIImage? { UIImage(contentsOfFile: photoURL(entry.id).path) }

    private func imageURL(_ id: UUID) -> URL { dir.appendingPathComponent("\(id.uuidString).jpg") }
    private func photoURL(_ id: UUID) -> URL { dir.appendingPathComponent("\(id.uuidString)-xt50.jpg") }

    private func save() {
        if let data = try? JSONEncoder().encode(entries) { try? data.write(to: indexURL, options: .atomic) }
    }

    /// Screenshots only: a few entries with illustrated snapshots.
    func loadDemo() {
        remove(entries.map(\.id))
        let now = Date()
        let samples: [(ShotType, Double, Double, Double, Int, Double, JournalEntry.PairedPhoto?)] = [
            (.landscape, 14, 8, 1.0 / 320, 125, 3600,
             JournalEntry.PairedPhoto(title: "f/8 · 1/250 · ISO 125", aperture: 8, shutter: 1.0 / 250, iso: 125, error: 0.3, date: nil)),
            (.portrait, 12, 2.8, 1.0 / 640, 125, 7200, nil),
            (.night, 3, 8, 6, 125, 86400,
             JournalEntry.PairedPhoto(title: "f/8 · 4s · ISO 125", aperture: 8, shutter: 4, iso: 125, error: -0.7, date: nil)),
        ]
        for (shot, ev, n, t, iso, ago, paired) in samples.reversed() {
            let renderer = ImageRenderer(content: DemoSceneView(shot: shot).frame(width: 120, height: 120))
            renderer.scale = 2
            let entry = JournalEntry(date: now.addingTimeInterval(-ago), ev: ev, shot: shot.rawValue,
                                     lens: Lens.all[0].name, aperture: n, shutter: t, iso: iso, flash: nil,
                                     spot: shot == .portrait, paired: paired)
            add(entry, snapshot: renderer.uiImage?.jpegData(compressionQuality: 0.8))
        }
    }
}

// MARK: - Screens

struct JournalView: View {
    @ObservedObject private var store = JournalStore.shared
    @AppStorage("journalOnHold") private var saveOnHold = true
    @State private var picked: [PhotosPickerItem] = []
    @State private var working = false
    @State private var pairedCount: Int?

    var body: some View {
        List {
            SpecSection {
                Toggle("Save when I tap Hold", isOn: $saveOnHold)
                PhotosPicker(selection: $picked, maxSelectionCount: 50, matching: .images, preferredItemEncoding: .current) {
                    Label("Pair X-T50 photos", systemImage: "photo.on.rectangle.angled")
                }
                .disabled(store.entries.isEmpty)
                if working {
                    HStack(spacing: 10) { ProgressView(); Text("Reading photos…").font(Theme.mono(12)) }
                } else if let pairedCount {
                    Text("Paired \(pairedCount) photo\(pairedCount == 1 ? "" : "s").").font(.footnote).foregroundStyle(Theme.inkMuted)
                }
            } footer: {
                Text("Each Hold saves the suggestion, the shot type, the time and a phone snapshot, on this iPhone only. Pair photos to see how each X-T50 shot came out: each photo goes with the latest entry before it was taken.")
            }

            SpecSection {
                if store.entries.isEmpty {
                    Text("Nothing saved yet. Point at a scene and tap Hold.").foregroundStyle(Theme.inkMuted)
                }
                ForEach(store.entries) { entry in
                    NavigationLink {
                        JournalDetail(entry: entry)
                    } label: {
                        JournalRow(entry: entry, snapshot: store.snapshot(entry))
                    }
                }
                .onDelete { offsets in store.remove(offsets.map { store.entries[$0].id }) }
            }
        }
        .specForm()
        .navigationTitle("Shot journal")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: picked) { _, items in pair(items) }
    }

    private func pair(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        working = true
        Task {
            var count = 0
            for item in items {
                guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
                let result = await Task.detached(priority: .userInitiated) { ShotReviewer.review(data) }.value
                guard case let .success(review) = result, let date = review.photo.date,
                      var entry = Journal.entry(for: date, in: store.entries) else { continue }
                entry.paired = JournalEntry.PairedPhoto(review)
                store.update(entry, photo: review.photo.thumbnail?.jpegData(compressionQuality: 0.8))
                count += 1
            }
            pairedCount = count
            working = false
            picked = []
        }
    }
}

extension JournalEntry.PairedPhoto {
    init(_ review: ShotReview) {
        self.init(title: review.photo.title, aperture: review.n, shutter: review.t, iso: review.iso,
                  error: review.error, date: review.photo.date)
    }
}

private struct JournalRow: View {
    let entry: JournalEntry
    let snapshot: UIImage?

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let snapshot { Image(uiImage: snapshot).resizable().scaledToFill() } else { Theme.paper }
            }
            .frame(width: 56, height: 56)
            .clipped()
            .overlay(Rectangle().strokeBorder(Theme.rule, lineWidth: 1))
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.settingsTitle).font(Theme.mono(13, .bold))
                Text("\(entry.shotType?.title ?? entry.shot)\(entry.spot ? " · spot" : "")\(entry.flash.map { " · ⚡ \($0)" } ?? "") · EV \(String(format: "%.1f", entry.ev))")
                    .font(Theme.mono(11)).foregroundStyle(Theme.inkMuted)
                Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                    .font(Theme.mono(10)).foregroundStyle(Theme.inkMuted)
            }
            Spacer(minLength: 0)
            if let paired = entry.paired {
                Text(abs(paired.error) < 0.3 ? "OK" : String(format: "%+.1f", paired.error).replacingOccurrences(of: "-", with: "−"))
                    .font(Theme.mono(11, .bold))
                    .foregroundStyle(abs(paired.error) < 0.3 ? Theme.ink : Theme.onSignal)
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background(abs(paired.error) < 0.3 ? Color.clear : Theme.signal)
                    .overlay(Rectangle().strokeBorder(abs(paired.error) < 0.3 ? Theme.rule : Theme.signal, lineWidth: 1))
                    .accessibilityLabel("X-T50 photo: \(ShotReviewer.verdict(paired.error))")
            }
        }
    }
}

struct JournalDetail: View {
    let entry: JournalEntry
    @ObservedObject private var store = JournalStore.shared
    @State private var picked: PhotosPickerItem?
    @State private var message: String?

    private var current: JournalEntry { store.entries.first { $0.id == entry.id } ?? entry }

    var body: some View {
        List {
            SpecSection {
                HStack(spacing: 8) {
                    tile(store.snapshot(current), "iPhone")
                    tile(store.photo(current), "X-T50")
                }
                .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
            }
            SpecSection("Suggested") {
                LabeledContent("Settings", value: current.settingsTitle)
                LabeledContent("Shot type", value: current.shotType?.title ?? current.shot)
                LabeledContent("Light", value: String(format: "EV %.1f", current.ev) + (current.spot ? " (spot)" : ""))
                if let flash = current.flash { LabeledContent("Flash", value: flash) }
                LabeledContent("Lens", value: current.lens)
                LabeledContent("Saved", value: current.date.formatted(date: .abbreviated, time: .shortened))
            }
            .font(Theme.mono(12))
            SpecSection {
                if let paired = current.paired {
                    LabeledContent("Photo", value: paired.title)
                    LabeledContent("Came out", value: ShotReviewer.verdict(paired.error))
                    if let diff = current.settingsDifference {
                        Text(abs(diff) < 0.3
                             ? "You used settings within a third of a stop of the suggestion."
                             : String(format: "Your settings let in %.1f stops %@ light than suggested.", abs(diff), diff > 0 ? "more" : "less"))
                            .font(.footnote).foregroundStyle(Theme.inkMuted)
                    }
                }
                PhotosPicker(selection: $picked, matching: .images, preferredItemEncoding: .current) {
                    Label(current.paired == nil ? "Pair the X-T50 photo" : "Pair a different photo", systemImage: "photo")
                }
                if let message { Text(message).font(.footnote).foregroundStyle(Theme.signalText) }
            } header: {
                Text("On the X-T50")
            }
            .font(Theme.mono(12))
        }
        .specForm()
        .navigationTitle(current.shotType?.title ?? "Entry")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: picked) { _, item in pair(item) }
    }

    private func pair(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            message = nil
            if let data = try? await item.loadTransferable(type: Data.self) {
                switch await Task.detached(priority: .userInitiated) { ShotReviewer.review(data) }.value {
                case let .success(review):
                    var updated = current
                    updated.paired = JournalEntry.PairedPhoto(review)
                    store.update(updated, photo: review.photo.thumbnail?.jpegData(compressionQuality: 0.8))
                case let .failure(error):
                    message = error.message
                }
            }
            picked = nil
        }
    }

    private func tile(_ image: UIImage?, _ label: String) -> some View {
        VStack(spacing: 4) {
            Group {
                if let image { Image(uiImage: image).resizable().scaledToFill() } else { Theme.paper.overlay(Text("–")) }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 140)
            .clipped()
            .overlay(Rectangle().strokeBorder(Theme.rule, lineWidth: 1))
            Text(label).font(Theme.label).textCase(.uppercase).foregroundStyle(Theme.inkMuted)
        }
    }
}
