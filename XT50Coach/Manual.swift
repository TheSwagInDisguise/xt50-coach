import PDFKit
import SafariServices
import SwiftUI

/// Pages of Fujifilm's official online X-T50 manual. The app links to them; it never copies the manual.
enum ManualLink: String {
    case home = ""
    case parts = "about_this_camera/parts/"
    case shootingMode = "taking_photo/shooting_mode/"
    case iso = "taking_photo/iso/"
    case metering = "taking_photo/photometry/"
    case exposureComp = "taking_photo/exposure/"
    case autofocus = "taking_photo/autofocus/"
    case manualFocus = "taking_photo/manual-focus/"
    case shootingMenu = "menu_shooting/shooting_setting/"
    case qualityMenu = "menu_shooting/image_quality_setting/"
    case screenMenu = "menu_setup/screen_set-up/"
    case buttonDialMenu = "menu_setup/button-dial_setting/"
    case quickMenu = "shortcuts/quick_menu/"
    case flash = "taking_photo/flash/"
    case flashSettings = "menu_shooting/flash_setting/"

    static let base = "https://fujifilm-dsc.com/en/manual/x-t50/"
    var url: URL { URL(string: Self.base + rawValue)! }
}

struct WebPage: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let controller = SFSafariViewController(url: url)
        controller.preferredControlTintColor = UIColor(named: "AccentColor")
        return controller
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

// MARK: - Offline PDF

/// Downloads Fujifilm's PDF manual straight from fujifilm-dsc.com into the app's Documents folder.
@MainActor
final class ManualPDFStore: ObservableObject {
    static let remoteURL = URL(string: "https://fujifilm-dsc.com/en/manual/x-t50/x-t50_manual_en_s_f.pdf")!
    nonisolated static let localURL: URL = FileManager.default
        .urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("X-T50 Owner's Manual.pdf")

    @Published var progress: Double?
    @Published var isDownloaded = FileManager.default.fileExists(atPath: ManualPDFStore.localURL.path)
    @Published var errorMessage: String?
    private var observation: NSKeyValueObservation?

    var sizeLabel: String {
        let bytes = (try? FileManager.default.attributesOfItem(atPath: Self.localURL.path)[.size] as? Int) ?? 0
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    func download() {
        progress = 0
        errorMessage = nil
        // The store is main-actor isolated (so Sendable); holding it until the download ends is fine.
        let task = URLSession.shared.downloadTask(with: Self.remoteURL) { temp, response, error in
            var failure: String?
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if let temp, status == 200 {
                do {
                    try? FileManager.default.removeItem(at: Self.localURL)
                    try FileManager.default.moveItem(at: temp, to: Self.localURL)
                } catch {
                    failure = error.localizedDescription
                }
            } else {
                failure = error?.localizedDescription ?? "Download failed (HTTP \(status))."
            }
            Task { @MainActor in
                self.progress = nil
                self.observation = nil
                self.errorMessage = failure
                self.isDownloaded = FileManager.default.fileExists(atPath: Self.localURL.path)
            }
        }
        observation = task.progress.observe(\.fractionCompleted) { p, _ in
            let value = p.fractionCompleted
            Task { @MainActor in
                if self.progress != nil { self.progress = value }
            }
        }
        task.resume()
    }

    func delete() {
        try? FileManager.default.removeItem(at: Self.localURL)
        isDownloaded = false
    }
}

private final class PDFViewHolder {
    let view = PDFView()
}

private struct PDFKitView: UIViewRepresentable {
    let view: PDFView
    let url: URL
    var page: Int?
    var query: String?

    func makeUIView(context: Context) -> PDFView {
        let document = PDFDocument(url: url)
        view.document = document
        view.autoScales = true
        view.displayDirection = .vertical
        view.isFindInteractionEnabled = true
        if let document, let page, let pdfPage = document.page(at: page) {
            var target: PDFSelection?
            if let query, !query.isEmpty {
                let onPage = document.findString(query, withOptions: [.caseInsensitive, .diacriticInsensitive])
                    .filter { $0.pages.contains(pdfPage) }
                onPage.forEach { $0.color = UIColor(Theme.signal).withAlphaComponent(0.45) }
                view.highlightedSelections = onPage
                target = onPage.first
            }
            // Wait for the first layout pass, otherwise PDFView ignores the jump.
            DispatchQueue.main.async {
                if let target { view.go(to: target) } else { view.go(to: pdfPage) }
            }
        }
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {}
}

struct ManualPDFView: View {
    let url: URL
    var page: Int? = nil
    var query: String? = nil
    @State private var holder = PDFViewHolder()

    var body: some View {
        PDFKitView(view: holder.view, url: url, page: page, query: query)
            .ignoresSafeArea(edges: .bottom)
            .navigationTitle(page.map { "Owner's manual · p. \($0 + 1)" } ?? "Owner's manual")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        (holder.view.findInteraction as UIFindInteraction?)?.presentFindNavigator(showingReplace: false)
                    } label: {
                        Image(systemName: "magnifyingglass")
                    }
                    .accessibilityLabel("Search the manual")
                    ShareLink(item: url)
                }
            }
    }
}

// MARK: - Setup checklist (the app's own wording; each item links to the official page)

struct SetupItem: Identifiable {
    let id: String
    let title: String
    let detail: String
    let link: ManualLink
}

enum SetupChecklist {
    static let items: [SetupItem] = [
        SetupItem(id: "lever", title: "Auto mode selector lever off AUTO",
                  detail: "The small lever by the shutter speed dial. Set it to P/S/A/M; at AUTO the camera picks everything and ignores your dials.",
                  link: .shootingMode),
        SetupItem(id: "dials", title: "Shutter dial and aperture ring off A",
                  detail: "Full manual (M) is simply both set to numbers. Lenses with an A ↔ aperture switch: slide it to manual. XC lenses without a ring use the front command dial.",
                  link: .shootingMode),
        SetupItem(id: "iso", title: "ISO off AUTO",
                  detail: "Press Q, highlight ISO and turn the rear command dial to a number rather than AUTO1–3. Also in MENU/OK → SHOOTING SETTING → ISO.",
                  link: .iso),
        SetupItem(id: "expcomp", title: "Exposure compensation dial at 0",
                  detail: "Keeps the camera's exposure scale honest, so it agrees with this app.",
                  link: .exposureComp),
        SetupItem(id: "preview", title: "Preview exposure on screen",
                  detail: "SET UP → SCREEN SETTING → PREVIEW EXP./WB IN MANUAL MODE → PREVIEW EXP./WB. The screen then gets brighter or darker as you change settings, so you see the result before you shoot.",
                  link: .screenMenu),
        SetupItem(id: "metering", title: "Metering on MULTI",
                  detail: "Q → PHOTOMETRY → MULTI is a good default. The X-T50 only uses this setting when FACE/EYE DETECTION and SUBJECT DETECTION are off; otherwise it meters for the detected face or subject.",
                  link: .metering),
        SetupItem(id: "raw", title: "Shoot FINE+RAW",
                  detail: "MENU/OK → IMAGE QUALITY SETTING → IMAGE QUALITY → FINE+RAW. RAW keeps extra highlight and shadow detail, so a slightly wrong exposure can be rescued later.",
                  link: .qualityMenu),
        SetupItem(id: "focus", title: "Know the focus mode selector",
                  detail: "On the front of the camera beside the lens: S for still subjects, C for moving ones, M for manual focus (stars, night scenes).",
                  link: .autofocus),
        SetupItem(id: "timer", title: "Tripod shots: 2-second self-timer",
                  detail: "Q → SELF-TIMER → 2 SEC, so pressing the button doesn't shake the camera. It switches off when the camera does unless SAVE SELF-TIMER SETTING is ON.",
                  link: .shootingMenu),
        SetupItem(id: "nr", title: "Long exposures: LONG EXPOSURE NR on",
                  detail: "MENU/OK → IMAGE QUALITY SETTING → LONG EXPOSURE NR → ON reduces speckled noise in night and star photos. Expect a short wait after each shot.",
                  link: .qualityMenu),
        SetupItem(id: "dialiso", title: "Optional: ISO on a command dial",
                  detail: "SET UP → BUTTON/DIAL SETTING → COMMAND DIAL SETTING can put ISO on a command dial for faster changes than the Q menu.",
                  link: .buttonDialMenu),
    ]
}

// MARK: - Manual screen

struct ManualView: View {
    @StateObject private var pdf = ManualPDFStore()
    @StateObject private var index = ManualIndex()
    @AppStorage("setupChecklistDone") private var doneRaw = ""
    @State private var page: WebPage?
    @State private var learn: LearnRoute?
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss
    var showsDoneButton = false

    private var done: Set<String> { Set(doneRaw.split(separator: ",").map(String.init)) }

    var body: some View {
        List {
            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                mainContent
            } else {
                ManualSearchResults(query: query, index: index, pdf: pdf) { page = WebPage(url: $0.url) }
            }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Search controls, checklist and manual")
        .onAppear {
            index.loadIfNeeded()
            if CameraManager.isDemo, let demoQuery = UserDefaults.standard.string(forKey: "demoManualQuery") {
                query = demoQuery
            }
            if CameraManager.isDemo, learn == nil, let demo = UserDefaults.standard.string(forKey: "demoLearn") {
                learn = demo == "cheat" ? .cheatSheet : Int(demo).map { .lesson($0) }
            }
        }
        .onChange(of: pdf.isDownloaded) { _, downloaded in
            if downloaded { index.loadIfNeeded() } else { index.reset() }
        }
        .specForm()
        .navigationTitle("Learn & manual")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showsDoneButton {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .sheet(item: $page) { SafariView(url: $0.url).ignoresSafeArea() }
        .navigationDestination(item: $learn) { LearnDestination(route: $0) }
        .navigationDestination(for: LearnRoute.self) { LearnDestination(route: $0) }
    }

    @ViewBuilder
    private var mainContent: some View {
            LearnSection { learn = $0 }

            SpecSection {
                Button {
                    page = WebPage(url: ManualLink.home.url)
                } label: {
                    Label("Read the online manual", systemImage: "safari")
                }
                Button {
                    page = WebPage(url: ManualLink.parts.url)
                } label: {
                    Label("Parts of the camera", systemImage: "camera.viewfinder")
                }
                pdfRow
            } header: {
                Text("Official Fujifilm manual")
            } footer: {
                Text("The manual is Fujifilm's and opens from fujifilm-dsc.com. The PDF (about 8 MB) downloads straight from Fujifilm to this iPhone so you can read it without a signal.")
            }

            SpecSection {
                ForEach(SetupChecklist.items) { item in
                    checklistRow(item)
                }
                if !done.isEmpty {
                    Button("Reset checklist", role: .destructive) { doneRaw = "" }
                }
            } header: {
                HStack {
                    Text("Set up for manual shooting")
                    Spacer()
                    Text("\(done.intersection(SetupChecklist.items.map(\.id)).count)/\(SetupChecklist.items.count)")
                        .font(Theme.mono(12, .bold))
                }
            } footer: {
                Text("A one-time setup in this app's own words. Tap \"Manual\" on any item for Fujifilm's page.")
            }
    }

    @ViewBuilder
    private var pdfRow: some View {
        if pdf.isDownloaded {
            NavigationLink {
                ManualPDFView(url: ManualPDFStore.localURL)
            } label: {
                LabeledContent {
                    Text(pdf.sizeLabel)
                } label: {
                    Label("Open offline PDF", systemImage: "doc.richtext")
                }
            }
            .swipeActions {
                Button("Delete", role: .destructive) { pdf.delete() }
            }
        } else if let progress = pdf.progress {
            VStack(alignment: .leading, spacing: 6) {
                Label("Downloading PDF…", systemImage: "arrow.down.circle")
                ProgressView(value: progress)
            }
        } else {
            Button {
                pdf.download()
            } label: {
                Label("Download PDF for offline use", systemImage: "arrow.down.circle")
            }
            if let error = pdf.errorMessage {
                Text(error).font(.footnote).foregroundStyle(.red)
            }
        }
    }

    private func checklistRow(_ item: SetupItem) -> some View {
        let isDone = done.contains(item.id)
        return HStack(alignment: .top, spacing: 12) {
            Button {
                var set = done
                if isDone { set.remove(item.id) } else { set.insert(item.id) }
                doneRaw = set.sorted().joined(separator: ",")
            } label: {
                Image(systemName: isDone ? "checkmark.square.fill" : "square")
                    .font(.title3)
                    .foregroundStyle(isDone ? Theme.signal : Theme.inkMuted)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isDone ? "Mark not done" : "Mark done")

            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(Theme.mono(13, .bold))
                    .strikethrough(isDone, color: Theme.inkMuted)
                    .foregroundStyle(isDone ? Theme.inkMuted : Theme.ink)
                Text(item.detail).font(.footnote).foregroundStyle(Theme.inkMuted)
                Button("→ Manual") {
                    page = WebPage(url: item.link.url)
                }
                .font(Theme.mono(12, .medium))
                .buttonStyle(.borderless)
            }
        }
        .padding(.vertical, 2)
    }
}
