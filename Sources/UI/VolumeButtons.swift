#if os(iOS)
import AVFoundation
import MediaPlayer
import SwiftUI

/// Turns the phone's volume buttons into the TV's while `isEnabled`.
///
/// iOS doesn't hand apps volume-button presses, so this watches the system volume, turns each
/// change into a TV key, and puts the volume back. The (invisible) MPVolumeView in the hierarchy
/// stops iOS from drawing its volume HUD, and its slider is how the volume gets put back.
struct VolumeButtons: UIViewRepresentable {
    var isEnabled: Bool
    var onPress: (RemoteKey) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let container = UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        container.isUserInteractionEnabled = false
        container.clipsToBounds = true
        let volumeView = MPVolumeView(frame: CGRect(x: -1000, y: -1000, width: 1, height: 1))
        volumeView.alpha = 0.0001
        container.addSubview(volumeView)
        context.coordinator.volumeView = volumeView
        return container
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.onPress = onPress
        if isEnabled { context.coordinator.start() } else { context.coordinator.stop() }
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: Coordinator) {
        coordinator.stop()
    }

    @MainActor
    final class Coordinator {
        weak var volumeView: MPVolumeView?
        var onPress: ((RemoteKey) -> Void)?
        private var hold = VolumeHold()
        private var observation: NSKeyValueObservation?
        private var lifecycle: [NSObjectProtocol] = []
        private var letGo: DispatchWorkItem?
        private var backgroundTask: UIBackgroundTaskIdentifier = .invalid

        init() {
            // Let go the moment the app stops being frontmost, before SwiftUI gets round to
            // updating `isEnabled`, so the person's volume is back before they're in another app.
            let center = NotificationCenter.default
            for name in [UIApplication.willResignActiveNotification, UIApplication.didEnterBackgroundNotification] {
                lifecycle.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.stop() }
                })
            }
        }

        deinit { lifecycle.forEach(NotificationCenter.default.removeObserver) }

        func start() {
            guard !hold.isHolding, UIApplication.shared.applicationState == .active else { return }
            letGo?.cancel()
            letGo = nil
            let session = AVAudioSession.sharedInstance()
            // Ambient mixes with other audio and follows the silent switch: this never plays anything.
            try? session.setCategory(.ambient, options: .mixWithOthers)
            guard (try? session.setActive(true)) != nil else { return }
            if observation == nil {
                observation = session.observe(\.outputVolume, options: [.old, .new]) { [weak self] _, change in
                    guard let new = change.newValue, let old = change.oldValue else { return }
                    Task { @MainActor in self?.volumeChanged(from: old, to: new) }
                }
            }
            apply(hold.start(current: session.outputVolume))
            endBackgroundTask()
        }

        func stop() {
            guard hold.isHolding else { return }
            // Keep the session and the observer until the restore is seen to land, with a little
            // background time so it can, then let go of the audio session either way.
            if backgroundTask == .invalid {
                backgroundTask = UIApplication.shared.beginBackgroundTask { [weak self] in
                    MainActor.assumeIsolated { self?.release() }
                }
            }
            // Holds on to self: if the view is gone, this still hands the audio session back.
            let work = DispatchWorkItem { MainActor.assumeIsolated { self.release() } }
            letGo = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
            apply(hold.stop())
        }

        private func volumeChanged(from old: Float, to new: Float) {
            apply(hold.volumeChanged(from: old, to: new))
        }

        private func apply(_ effects: [VolumeHold.Effect]) {
            for effect in effects {
                switch effect {
                case .set(let value): setVolume(value)
                case .press(let key): onPress?(key)
                case .restored: if !hold.isHolding { release() }
                }
            }
        }

        /// Stops watching the volume and hands audio back to other apps.
        private func release() {
            letGo?.cancel()
            letGo = nil
            guard !hold.isHolding else { return }
            observation?.invalidate()
            observation = nil
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            endBackgroundTask()
        }

        private func endBackgroundTask() {
            guard backgroundTask != .invalid else { return }
            UIApplication.shared.endBackgroundTask(backgroundTask)
            backgroundTask = .invalid
        }

        private func setVolume(_ value: Float) {
            guard let slider = volumeView?.subviews.compactMap({ $0 as? UISlider }).first else { return }
            // The slider only takes effect after the current run loop pass.
            DispatchQueue.main.async { slider.value = value }
        }
    }
}
#endif
