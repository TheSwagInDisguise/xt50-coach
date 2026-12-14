import SwiftUI

/// A lens the user describes in Settings. Stored on the device as JSON in UserDefaults ("customLenses").
struct CustomLens: Codable, Identifiable, Equatable {
    var id: String = "custom-" + UUID().uuidString
    var name: String = ""
    var shortest: Double = 35
    var longest: Double = 35
    /// Widest aperture at the short end.
    var widest: Double = 2.8
    /// Widest aperture at the long end (zooms only).
    var widestTele: Double = 2.8
    var hasRing: Bool = true

    var isZoom: Bool { longest > shortest }

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty { return trimmed }
        let focal = isZoom ? "\(Int(shortest))-\(Int(longest))mm" : "\(Int(shortest))mm"
        let f = isZoom && widestTele > widest
            ? "f/\(Self.number(widest))-\(Self.number(widestTele))" : "f/\(Self.number(widest))"
        return "Custom \(focal) \(f)"
    }

    var lens: Lens {
        Lens(id: id, name: displayName, widest: widest, focal: max(longest, shortest), shortest: shortest,
             hasRing: hasRing, widestTele: isZoom ? max(widestTele, widest) : nil)
    }

    /// What's wrong with the values, if anything (shown under the form; the lens can't be saved until it's empty).
    var problems: [String] {
        var list: [String] = []
        if !(4...1200).contains(shortest) || !(4...1200).contains(longest) {
            list.append("Focal lengths must be between 4 and 1200mm.")
        }
        if longest < shortest { list.append("The long end can't be shorter than the short end.") }
        if !(0.7...22).contains(widest) { list.append("The widest aperture must be between f/0.7 and f/22.") }
        if isZoom && widestTele < widest {
            list.append("At the long end the widest aperture is the same or a larger f-number than at the short end.")
        }
        return list
    }

    static func number(_ n: Double) -> String {
        n == n.rounded() ? String(Int(n)) : String(format: "%.1f", n)
    }

    // MARK: Storage

    static func decode(_ text: String) -> [CustomLens] {
        guard let data = text.data(using: .utf8), !data.isEmpty else { return [] }
        return (try? JSONDecoder().decode([CustomLens].self, from: data)) ?? []
    }

    static func encode(_ lenses: [CustomLens]) -> String {
        guard let data = try? JSONEncoder().encode(lenses) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    /// Built-in lenses followed by the user's own.
    static func allLenses(_ stored: String) -> [Lens] {
        Lens.all + decode(stored).map(\.lens)
    }
}

/// Settings screen listing the user's own lenses, with add, edit and delete.
struct CustomLensList: View {
    @AppStorage("customLenses") private var stored = ""
    @Binding var lensID: String
    @State private var editing: CustomLens?

    private var lenses: [CustomLens] { CustomLens.decode(stored) }

    var body: some View {
        List {
            SpecSection {
                if lenses.isEmpty {
                    Text("No lenses of your own yet.").foregroundStyle(Theme.inkMuted)
                }
                ForEach(lenses) { custom in
                    Button { editing = custom } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(custom.displayName).font(Theme.mono(13, .bold)).foregroundStyle(Theme.ink)
                                Text(custom.hasRing ? "Aperture ring on the lens" : "No aperture ring: front command dial")
                                    .font(.footnote).foregroundStyle(Theme.inkMuted)
                            }
                            Spacer()
                            if custom.id == lensID {
                                Image(systemName: "checkmark").foregroundStyle(Theme.signalText)
                            }
                        }
                    }
                }
                .onDelete { offsets in
                    var all = lenses
                    let removed = offsets.map { all[$0].id }
                    all.remove(atOffsets: offsets)
                    stored = CustomLens.encode(all)
                    if removed.contains(lensID) { lensID = Lens.all[0].id }
                }
                Button {
                    editing = CustomLens()
                } label: {
                    Label("Add a lens", systemImage: "plus")
                }
            } footer: {
                Text("For lenses that aren't in the list, including other brands on an adapter. Kept on this iPhone only. Swipe left to delete.")
            }
        }
        .specForm()
        .navigationTitle("Your lenses")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { lens in
            CustomLensEditor(lens: lens, isNew: !lenses.contains { $0.id == lens.id }) { saved in
                var all = lenses
                if let i = all.firstIndex(where: { $0.id == saved.id }) { all[i] = saved } else { all.append(saved) }
                stored = CustomLens.encode(all)
                lensID = saved.id
            }
        }
    }
}

struct CustomLensEditor: View {
    @State var lens: CustomLens
    let isNew: Bool
    let onSave: (CustomLens) -> Void
    @State private var zoom: Bool
    @Environment(\.dismiss) private var dismiss

    init(lens: CustomLens, isNew: Bool, onSave: @escaping (CustomLens) -> Void) {
        _lens = State(initialValue: lens)
        _zoom = State(initialValue: lens.isZoom)
        self.isNew = isNew
        self.onSave = onSave
    }

    private var result: CustomLens {
        var r = lens
        if !zoom {
            r.longest = r.shortest
            r.widestTele = r.widest
        }
        return r
    }

    var body: some View {
        NavigationStack {
            List {
                SpecSection {
                    TextField("Name (optional)", text: $lens.name)
                    Toggle("Zoom lens", isOn: $zoom)
                } footer: {
                    Text("Shown as “\(result.displayName)”.")
                }
                SpecSection("Focal length") {
                    Stepper(value: $lens.shortest, in: 4...1200, step: 1) {
                        LabeledContent(zoom ? "Short end" : "Focal length", value: "\(Int(lens.shortest))mm")
                    }
                    if zoom {
                        Stepper(value: $lens.longest, in: 4...1200, step: 1) {
                            LabeledContent("Long end", value: "\(Int(lens.longest))mm")
                        }
                    }
                }
                SpecSection {
                    Picker(zoom ? "At the short end" : "Widest aperture", selection: $lens.widest) {
                        ForEach(Self.apertureChoices, id: \.self) { Text(Scales.apertureLabel($0)).tag($0) }
                    }
                    if zoom {
                        Picker("At the long end", selection: $lens.widestTele) {
                            ForEach(Self.apertureChoices, id: \.self) { Text(Scales.apertureLabel($0)).tag($0) }
                        }
                    }
                } header: {
                    Text("Widest aperture")
                } footer: {
                    Text("The smallest f-number printed on the lens, e.g. 1:2.8–4.8 means f/2.8 at the short end and f/4.8 at the long end.")
                }
                SpecSection {
                    Toggle("Aperture ring", isOn: $lens.hasRing)
                } footer: {
                    Text("Without an aperture ring the X-T50 sets the aperture with the front command dial.")
                }
                if !result.problems.isEmpty {
                    SpecSection {
                        ForEach(result.problems, id: \.self) { Text($0).foregroundStyle(Theme.signalText) }
                    }
                }
            }
            .specForm()
            .navigationTitle(isNew ? "Add a lens" : "Edit lens")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(result)
                        dismiss()
                    }
                    .disabled(!result.problems.isEmpty)
                }
            }
        }
    }

    /// The ⅓-stop scale plus the in-between values common on zooms.
    static let apertureChoices: [Double] = (Scales.apertures + [1.7, 3.3, 4.8, 6.7]).sorted()
}
