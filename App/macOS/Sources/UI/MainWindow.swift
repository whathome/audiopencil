import SwiftUI

enum Page: String, CaseIterable, Identifiable, Hashable {
    case dictation, meetings, styles, writing, notes, settings
    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .dictation: "Dictation"
        case .meetings: "Meetings"
        case .styles: "Styles"
        case .writing: "My writing"
        case .notes: "Notes"
        case .settings: "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .dictation: "keyboard"
        case .meetings: "person.2.wave.2"
        case .styles: "paintbrush.pointed"
        case .writing: "text.quote"
        case .notes: "book.closed"
        case .settings: "gearshape"
        }
    }
}

/// Sidebar window. The sidebar collapses to a rail of icons (toolbar button, or automatically when
/// the window is narrow) instead of disappearing.
struct MainWindow: View {
    @Bindable var app: AppModel
    @AppStorage("sidebarCollapsed") private var collapsed = false

    private var expandedMaximumWidth: CGFloat {
        let contentWidth = app.page == .settings ? SettingsLayout.contentWidth + 48 : 980
        return SidebarWindowLayout.sidebarWidth + 1 + contentWidth
    }

    private var maximumWidth: CGFloat {
        expandedMaximumWidth - (collapsed ? SidebarWindowLayout.sidebarWidth - SidebarWindowLayout.railWidth : 0)
    }

    var body: some View {
        GeometryReader { geometry in
            let rail = collapsed || geometry.size.width < SidebarWindowLayout.railBelowWidth
            HStack(spacing: 0) {
                Sidebar(app: app, rail: rail)
                    .frame(width: rail ? SidebarWindowLayout.railWidth : SidebarWindowLayout.sidebarWidth)
                    .background(SidebarMaterial())
                Divider()
                VStack(spacing: 0) {
                    if app.page != .dictation, app.dictation.isActive || app.recordings.isProcessing {
                        RecorderActivityStatus(app: app)
                            .padding(.horizontal, 24).padding(.vertical, 12)
                        Divider()
                    }
                    if app.hotkeyTimedOut {
                        Label("Keyboard shortcuts were paused to protect typing. Quit and reopen Audio Pencil to restore them. You can still dictate from the menu bar.", systemImage: "exclamationmark.triangle")
                            .font(.callout)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 12)
                        Divider()
                    }
                    if app.meetings.isProcessing,
                       app.page != .meetings || app.meetings.selectedID != app.meetings.processingID {
                        MeetingProcessingStatus(app: app)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 12)
                        Divider()
                    }
                    detail
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(.background)
            }
            .animation(.easeInOut(duration: 0.18), value: rail)
            #if DEBUG
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("AudioPencil.toggleSidebar"))) { _ in
                toggleSidebar(rail: rail)
            }
            #endif
            .toolbar {
                ToolbarItem(placement: .navigation) {
                    Button {
                        toggleSidebar(rail: rail)
                    } label: {
                        Image(systemName: "sidebar.left")
                    }
                    .help(rail ? "Show sidebar" : "Collapse sidebar to icons")
                    .accessibilityLabel(rail ? "Show sidebar" : "Collapse sidebar")
                }
                if #available(macOS 26.0, *) {
                    ToolbarItem(placement: .navigation) {
                        AppBrand()
                    }
                    .sharedBackgroundVisibility(.hidden)
                } else {
                    ToolbarItem(placement: .navigation) {
                        AppBrand()
                    }
                }
            }
        }
        .frame(minWidth: 520, maxWidth: maximumWidth, minHeight: 560, maxHeight: .infinity)
        .toolbar(removing: .title)
        .toolbarBackground(.bar, for: .windowToolbar)
        .toolbarBackgroundVisibility(.visible, for: .windowToolbar)
    }

    private func toggleSidebar(rail: Bool) {
        collapsed = !rail
        guard rail, let window = NSApp.windows.first(where: { $0.identifier?.rawValue == "main" }) ?? NSApp.keyWindow else { return }
        let maximum = expandedMaximumWidth
        DispatchQueue.main.async {
            guard !collapsed else { return }
            SidebarWindowLayout.expand(window, maximumContentWidth: maximum)
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch app.page {
        case .dictation: DictationPage(app: app)
        case .meetings: MeetingsPage(app: app, meetings: app.meetings)
        case .styles: StylesPage(app: app)
        case .writing: WritingPage(app: app)
        case .notes: NotesPage(app: app, notes: app.notes)
        case .settings: SettingsView(app: app, embedded: true)
        }
    }
}

private struct AppBrand: View {
    var body: some View {
        HStack(spacing: 10) {
            // Read the bundle directly rather than Launch Services' potentially stale icon.
            Image(nsImage: Bundle.main.image(forResource: "AppIcon") ?? NSApp.applicationIconImage)
                .resizable()
                .frame(width: 26, height: 26)
                .accessibilityHidden(true)
            Text("Audio Pencil")
                .font(.system(size: 15, weight: .semibold))
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .frame(height: 36)
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

/// The translucent sidebar background macOS uses for source lists.
private struct SidebarMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .sidebar
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

private struct Sidebar: View {
    @Bindable var app: AppModel
    let rail: Bool

    private let mainPages: [Page] = [.dictation, .meetings, .styles, .writing, .notes]
    private let setupPages: [Page] = [.settings]

    var body: some View {
        VStack(alignment: rail ? .center : .leading, spacing: rail ? 8 : 2) {
            ForEach(mainPages) { row($0) }
            Spacer().frame(height: 14)
            ForEach(setupPages) { row($0) }
            Spacer()
            footer
        }
        .padding(.horizontal, rail ? 8 : 10)
        .padding(.top, 24)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: rail ? .top : .topLeading)
    }

    @ViewBuilder
    private var footer: some View {
        if !rail {
            VStack(alignment: .leading, spacing: 2) {
                Label("Private, on-device", systemImage: "lock.fill").foregroundStyle(.secondary)
                Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–")")
                    .foregroundStyle(.tertiary)
            }
            .font(.caption)
            .padding(.horizontal, 6)
        }
    }

    private func icon(_ page: Page) -> some View {
        Image(systemName: page.symbol)
            .resizable()
            .scaledToFit()
            .frame(width: 16, height: 16)
    }

    private func row(_ page: Page) -> some View {
        let selected = app.page == page
        return Button {
            app.page = page
        } label: {
            Group {
                if rail {
                    icon(page)
                        .frame(width: 40, height: 34)
                        .overlay(alignment: .topTrailing) { railBadge(page) }
                } else {
                    HStack {
                        Label { Text(page.title) } icon: { icon(page) }
                        Spacer()
                        badge(page)
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 30)
                }
            }
            .foregroundStyle(selected ? Color.white : Color.primary)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(selected ? Color.pencil : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled() // the filled highlight already shows the selection
        .help(rail ? Text(page.title) : Text(verbatim: ""))
        .accessibilityLabel(Text(page.title)) // the rail shows only the icon
        .accessibilityValue(attentionDescription(page).map { Text($0) } ?? Text(verbatim: ""))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// What the badge or rail dot says, in words, for VoiceOver.
    private func attentionDescription(_ page: Page) -> LocalizedStringResource? {
        switch page {
        case .dictation where app.dictation.isActive: dictationStatus
        case .meetings where app.meetings.ownsCapture: app.meetings.capture == .paused ? "Meeting paused" : "Meeting recording"
        case .settings where app.needsSetup: "Permissions need attention"
        case .settings where !app.vault.settings.isConfigured: "Not set up"
        default: nil
        }
    }

    @ViewBuilder
    private func badge(_ page: Page) -> some View {
        if page == .dictation, app.dictation.isActive {
            Text(dictationStatus).font(.caption2.weight(.medium)).foregroundStyle(selectedColor(page))
        } else if page == .meetings, app.meetings.ownsCapture {
            Text(app.meetings.capture == .paused ? "Paused" : "Recording").font(.caption2.weight(.medium)).foregroundStyle(selectedColor(page))
        } else if page == .settings, app.needsSetup || !app.vault.settings.isConfigured {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(app.page == page ? Color.black : Color.orange)
                .background {
                    if app.page == page { Circle().fill(.white) }
                }
        }
    }

    private var dictationStatus: LocalizedStringResource {
        switch app.dictation.phase {
        case .recording: app.dictation.isPaused ? "Paused" : "Recording"
        case .starting: "Starting"
        case .finishing: "Finishing"
        case .idle: "Ready"
        }
    }

    /// Rails have no room for text: a dot says something needs attention.
    @ViewBuilder
    private func railBadge(_ page: Page) -> some View {
        let needsAttention = (page == .settings && (app.needsSetup || !app.vault.settings.isConfigured))
            || (page == .dictation && app.dictation.isActive)
            || (page == .meetings && app.meetings.ownsCapture)
        if needsAttention {
            Circle()
                .fill(app.page == page ? Color.black : page == .settings ? Color.orange : Color.pencil)
                .frame(width: 8, height: 8)
                .overlay {
                    if app.page == page { Circle().strokeBorder(.white, lineWidth: 1) }
                }
                .offset(x: -3, y: 3)
        }

    }

    private func selectedColor(_ page: Page) -> Color { app.page == page ? .white : .secondary }
}
