import AppKit
import SwiftUI

/// Extras tab with upcoming events, a camera mirror and quick actions.
struct ExtrasView: View {
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        HStack(spacing: 8) {
            if settings.calendarEnabled {
                CalendarCard()
            }
            if settings.mirrorEnabled {
                MirrorCard()
                    .frame(width: settings.calendarEnabled ? 150 : nil)
            }
            if settings.quickActionsEnabled {
                ActionsCard()
                    .frame(width: settings.calendarEnabled || settings.mirrorEnabled ? 150 : nil)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 14)
    }
}

// MARK: - Calendar

struct CalendarCard: View {
    @EnvironmentObject var calendar: CalendarManager

    var body: some View {
        Card(title: "Up next") {
            EmptyView()
        } content: {
            switch calendar.access {
            case .unknown:
                VStack(spacing: 8) {
                    placeholder("calendar", "See today's and tomorrow's events here")
                    Button(action: { calendar.requestAccess() }) {
                        Text("Allow calendar")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Color.white.opacity(0.14)))
                    }
                    .buttonStyle(IslandButtonStyle())
                }
            case .denied:
                placeholder("calendar.badge.exclamationmark", "Calendar access is off. Turn it on in System Settings, Privacy and Security.")
            case .granted:
                if calendar.events.isEmpty {
                    placeholder("checkmark.circle", "Nothing else today or tomorrow")
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVStack(spacing: 4) {
                            ForEach(calendar.events) { event in
                                row(event)
                            }
                        }
                    }
                }
            }
        }
        .onAppear { calendar.refresh() }
    }

    private func row(_ event: CalendarManager.Item) -> some View {
        HStack(spacing: 7) {
            Capsule()
                .fill(event.color)
                .frame(width: 3, height: 20)
            VStack(alignment: .leading, spacing: 0) {
                Text(event.title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(timeText(event))
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundColor(Color.white.opacity(0.5))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 7)
        .frame(height: 30)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(0.07))
        )
    }

    private func timeText(_ event: CalendarManager.Item) -> String {
        let day = Calendar.current.isDateInToday(event.start) ? "Today" : "Tomorrow"
        if event.isAllDay { return "\(day), all day" }
        return "\(day), \(event.start.formatted(date: .omitted, time: .shortened))"
    }
}

// MARK: - Mirror

struct MirrorCard: View {
    @EnvironmentObject var camera: CameraManager

    var body: some View {
        Card(title: "Mirror") {
            if camera.isRunning {
                Button(action: { camera.stop() }) {
                    Text("Off")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundColor(Color.white.opacity(0.5))
                }
                .buttonStyle(IslandButtonStyle())
            }
        } content: {
            ZStack {
                if camera.isRunning {
                    CameraPreview(session: camera.session)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .transition(.opacity)
                } else if camera.isUnavailable {
                    placeholder("video.slash", "Camera access is off or no camera was found")
                } else {
                    Button(action: { camera.start() }) {
                        VStack(spacing: 6) {
                            Image(systemName: "person.crop.square")
                                .font(.system(size: 24))
                            Text("Tap to check yourself")
                                .font(.system(size: 10))
                        }
                        .foregroundColor(Color.white.opacity(0.45))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(IslandButtonStyle())
                }
            }
            .animation(.easeOut(duration: 0.25), value: camera.isRunning)
        }
        .onDisappear { camera.stop() }
    }
}

// MARK: - Quick actions

struct ActionsCard: View {
    @EnvironmentObject var displays: DisplayManager
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var media: MediaController

    private var accent: Color { settings.accent(artworkTint: media.tint) }
    private let rowHeight: CGFloat = 26

    var body: some View {
        Card(title: "Actions") {
            EmptyView()
        } content: {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 5) {
                    actionButton("moon.fill", "Sleep display") { QuickActions.sleepDisplay() }
                    if displays.hasExternalDisplay {
                        displayModePicker
                            .frame(height: rowHeight)
                            .transition(.opacity)
                    }
                    actionButton("display", "Displays") { QuickActions.openDisplaySettings() }
                    ForEach(settings.customLinks.filter(\.isValid)) { link in
                        actionButton("link", link.displayTitle) { QuickActions.open(link) }
                            .help(link.resolvedURL?.absoluteString ?? "")
                            .transition(.opacity)
                    }
                }
            }
            .animation(.easeOut(duration: 0.2), value: displays.hasExternalDisplay)
            .animation(.easeOut(duration: 0.2), value: settings.customLinks)
        }
    }

    /// Extend or mirror, shown only while another display is connected.
    private var displayModePicker: some View {
        HStack(spacing: 3) {
            modeButton("rectangle.split.2x1", "Extend", isOn: !displays.isMirroring) {
                displays.setMirroring(false)
            }
            modeButton("rectangle.on.rectangle", "Mirror", isOn: displays.isMirroring) {
                displays.setMirroring(true)
            }
        }
        .padding(2)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(0.08))
        )
    }

    private func modeButton(_ symbol: String, _ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(.system(size: 9, weight: .semibold))
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundColor(isOn ? .black : Color.white.opacity(0.75))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isOn ? accent : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(IslandButtonStyle())
        .help(title == "Mirror" ? "Show the same picture on every display" : "Use each display as separate space")
    }

    private func actionButton(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 16)
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundColor(Color.white.opacity(0.85))
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity)
            .frame(height: rowHeight)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white.opacity(0.08))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(IslandButtonStyle())
    }
}
