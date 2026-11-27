import AVFoundation
import AppKit
import EventKit
import SwiftUI

// MARK: - Calendar

/// Upcoming events for today and tomorrow, read through EventKit.
final class CalendarManager: ObservableObject {
    enum Access {
        case unknown, granted, denied
    }

    struct Item: Identifiable {
        let id: String
        let title: String
        let start: Date
        let isAllDay: Bool
        let color: Color
    }

    @Published private(set) var events: [Item] = []
    @Published private(set) var access: Access = .unknown

    private let store = EKEventStore()
    private var observer: NSObjectProtocol?

    init() {
        observer = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged, object: store, queue: .main
        ) { [weak self] _ in
            self?.refresh()
        }
    }

    /// Reloads events if access was already given. Never shows a prompt.
    func refresh() {
        let status = EKEventStore.authorizationStatus(for: .event)
        var allowed = false
        if #available(macOS 14.0, *) {
            allowed = status == .fullAccess
        } else {
            allowed = status == .authorized
        }

        if allowed {
            access = .granted
            load()
        } else if status == .notDetermined {
            access = .unknown
        } else {
            access = .denied
        }
    }

    func requestAccess() {
        if #available(macOS 14.0, *) {
            store.requestFullAccessToEvents { [weak self] granted, _ in
                DispatchQueue.main.async { self?.finishRequest(granted) }
            }
        } else {
            store.requestAccess(to: .event) { [weak self] granted, _ in
                DispatchQueue.main.async { self?.finishRequest(granted) }
            }
        }
    }

    private func finishRequest(_ granted: Bool) {
        access = granted ? .granted : .denied
        if granted { load() }
    }

    private func load() {
        let calendar = Calendar.current
        let now = Date()
        let startOfToday = calendar.startOfDay(for: now)
        guard let end = calendar.date(byAdding: .day, value: 2, to: startOfToday) else { return }

        let predicate = store.predicateForEvents(withStart: now, end: end, calendars: nil)
        let found = store.events(matching: predicate)
            .sorted(by: { $0.startDate < $1.startDate })
            .prefix(8)

        events = found.map { event in
            Item(
                id: "\(event.eventIdentifier ?? UUID().uuidString)-\(event.startDate.timeIntervalSince1970)",
                title: event.title ?? "Untitled",
                start: event.startDate,
                isAllDay: event.isAllDay,
                color: Color(nsColor: event.calendar.color)
            )
        }
    }
}

// MARK: - Camera mirror

/// Runs the camera only while the mirror card is switched on.
final class CameraManager: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var isUnavailable = false

    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "islet.camera")
    private var isConfigured = false

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            run()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    if granted { self?.run() } else { self?.isUnavailable = true }
                }
            }
        default:
            isUnavailable = true
        }
    }

    func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            if self.session.isRunning { self.session.stopRunning() }
            DispatchQueue.main.async { self.isRunning = false }
        }
    }

    private func run() {
        queue.async { [weak self] in
            guard let self else { return }
            if !self.isConfigured {
                guard let device = AVCaptureDevice.default(for: .video),
                      let input = try? AVCaptureDeviceInput(device: device),
                      self.session.canAddInput(input) else {
                    DispatchQueue.main.async { self.isUnavailable = true }
                    return
                }
                self.session.beginConfiguration()
                self.session.sessionPreset = .medium
                self.session.addInput(input)
                self.session.commitConfiguration()
                self.isConfigured = true
            }
            if !self.session.isRunning { self.session.startRunning() }
            DispatchQueue.main.async {
                self.isUnavailable = false
                self.isRunning = true
            }
        }
    }
}

/// AppKit view hosting the live preview, flipped like a mirror.
final class CameraPreviewView: NSView {
    private let previewLayer: AVCaptureVideoPreviewLayer

    init(session: AVCaptureSession) {
        previewLayer = AVCaptureVideoPreviewLayer(session: session)
        super.init(frame: .zero)
        wantsLayer = true
        previewLayer.videoGravity = .resizeAspectFill
        layer?.addSublayer(previewLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        previewLayer.setAffineTransform(.identity)
        previewLayer.frame = bounds
        previewLayer.setAffineTransform(CGAffineTransform(scaleX: -1, y: 1))
        CATransaction.commit()
    }
}

struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> CameraPreviewView {
        CameraPreviewView(session: session)
    }

    func updateNSView(_ nsView: CameraPreviewView, context: Context) {}
}

// MARK: - Quick actions

enum QuickActions {
    /// Opens Apple's Passwords app, or the Passwords pane in System Settings
    /// on macOS versions that do not have the app.
    static func openPasswords() {
        let workspace = NSWorkspace.shared
        if let app = workspace.urlForApplication(withBundleIdentifier: "com.apple.Passwords") {
            workspace.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
        } else if let pane = URL(string: "x-apple.systempreferences:com.apple.Passwords-Settings.extension") {
            workspace.open(pane)
        }
    }

    static func sleepDisplay() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["displaysleepnow"]
        try? process.run()
    }

    /// Opens a custom link in its default app. Plain addresses get https in front.
    static func open(_ link: CustomLink) {
        guard let url = link.resolvedURL else { return }
        NSWorkspace.shared.open(url)
    }

    static func openDisplaySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
}

// MARK: - Displays

/// Tracks connected displays and switches between mirroring and extending.
final class DisplayManager: ObservableObject {
    @Published private(set) var displayCount = 1
    @Published private(set) var isMirroring = false

    private var observer: NSObjectProtocol?

    init() {
        refresh()
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.refresh()
        }
    }

    /// More than one display is plugged in, mirrored or not.
    var hasExternalDisplay: Bool { displayCount > 1 }

    func refresh() {
        displayCount = Self.onlineDisplays().count
        isMirroring = CGDisplayIsInMirrorSet(CGMainDisplayID()) != 0
    }

    /// Mirror every display to the main one, or split them back into an extended desktop.
    func setMirroring(_ mirror: Bool) {
        let main = CGMainDisplayID()
        let others = Self.onlineDisplays().filter { $0 != main }
        guard !others.isEmpty else { return }

        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success else { return }
        for display in others {
            _ = CGConfigureDisplayMirrorOfDisplay(config, display, mirror ? main : CGDirectDisplayID(0))
        }
        if CGCompleteDisplayConfiguration(config, .permanently) != .success {
            _ = CGCancelDisplayConfiguration(config)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.refresh() }
    }

    private static func onlineDisplays() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &displays, &count) == .success else { return [] }
        return Array(displays.prefix(Int(count)))
    }
}
