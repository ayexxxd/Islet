import AppKit
import Combine
import SwiftUI

/// Creates every service once and wires them together.
final class AppModel: ObservableObject {
    let settings = AppSettings.shared
    let media = MediaController()
    let notes = NotesStore()
    let clipboard = ClipboardManager()
    let shelf = ShelfStore()
    let keepAwake = KeepAwake()
    let calendar = CalendarManager()
    let camera = CameraManager()
    let displays = DisplayManager()

    /// True while something live (music) should widen every compact island.
    @Published private(set) var isLive = false
    /// Called by any island's settings button.
    var openSettings: (() -> Void)?

    /// One state per island, one island per display.
    private var states: [WeakState] = []

    private struct WeakState {
        weak var value: IslandState?
    }

    private var bag = Set<AnyCancellable>()

    var islands: [IslandState] {
        states.compactMap(\.value)
    }

    /// Creates the state for a new island and connects it to shared services.
    func makeState() -> IslandState {
        let state = IslandState(settings: settings)
        state.onOpenSettings = { [weak self] in self?.openSettings?() }
        $isLive.assign(to: &state.$hasLiveActivity)

        // Dragging a file onto an island opens its shelf.
        state.$isDropTargeted
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self, weak state] targeted in
                guard let self, let state, targeted, self.settings.shelfEnabled else { return }
                state.expand(tab: .tools)
            }
            .store(in: &state.bag)

        states.removeAll { $0.value == nil }
        states.append(WeakState(value: state))
        return state
    }

    /// Shows a toast on every island that is closed.
    func broadcast(_ toast: Toast, duration: TimeInterval = 2.6) {
        for state in islands where !state.isExpanded {
            state.show(toast, duration: duration)
        }
    }

    func start() {
        settings.$mediaEnabled
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] enabled in
                if enabled { self?.media.start() } else { self?.media.stop() }
            }
            .store(in: &bag)

        settings.$mirrorEnabled
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] enabled in if !enabled { self?.camera.stop() } }
            .store(in: &bag)

        settings.$keepAwakeEnabled
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] enabled in
                guard let self, !enabled, self.keepAwake.isOn else { return }
                self.keepAwake.toggle()
            }
            .store(in: &bag)
        clipboard.limit = settings.clipboardLimit
        if settings.clipboardEnabled { clipboard.start() }

        // The compact island widens while music plays.
        Publishers.CombineLatest(media.$isPlaying, settings.$mediaEnabled)
            .map { $0 && $1 }
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] live in self?.isLive = live }
            .store(in: &bag)

        // Peek the new song when the track changes.
        media.$track
            .map { $0?.trackID }
            .removeDuplicates()
            .dropFirst()
            .debounce(for: .milliseconds(250), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, self.settings.mediaEnabled, self.settings.showTrackToasts,
                      self.media.isPlaying, let track = self.media.track else { return }
                let text = track.artist.isEmpty ? track.title : "\(track.title) · \(track.artist)"
                self.broadcast(Toast(icon: "music.note", text: text))
            }
            .store(in: &bag)

        settings.$clipboardEnabled
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] enabled in
                if enabled { self?.clipboard.start() } else { self?.clipboard.stop() }
            }
            .store(in: &bag)

        settings.$clipboardLimit
            .receive(on: RunLoop.main)
            .sink { [weak self] limit in self?.clipboard.limit = limit }
            .store(in: &bag)
    }
}
