import AVFoundation

/// Keeps at most one paused, prerolling player. No playback events are sent for a preload.
@MainActor
final class NextTrackBuffer {
    private var task: Task<Void, Never>?
    private var player: AVPlayer?
    private var trackID: String?
    private var created = Date.distantPast
    private var generation = UUID()
    private var readiness: NSKeyValueObservation?

    var bufferedSeconds: Double {
        player?.currentItem?.loadedTimeRanges.reduce(0) { $0 + $1.timeRangeValue.duration.seconds } ?? 0
    }

    func prepare(_ track: Track, makePlayer: @escaping (Track) async throws -> AVPlayer) {
        guard trackID != track.id else { return }
        clear()
        trackID = track.id
        let generation = self.generation
        task = Task { [weak self] in
            do {
                let player = try await makePlayer(track)
                guard let self, !Task.isCancelled, self.generation == generation else {
                    player.pause(); player.replaceCurrentItem(with: nil)
                    return
                }
                self.player = player
                self.created = Date()
                self.readiness = player.observe(\.status, options: [.initial, .new]) { [weak self] player, _ in
                    guard player.status == .readyToPlay else { return }
                    Task { @MainActor in
                        guard let self, self.generation == generation else { return }
                        self.readiness = nil
                        player.preroll(atRate: 1) { _ in }
                    }
                }
            } catch {
                guard let self, self.generation == generation else { return }
                self.clear() // Preload failure never interrupts the current track.
            }
        }
    }

    func take(_ track: Track) -> AVPlayer? {
        guard trackID == track.id, Date().timeIntervalSince(created) < 240,
              let player, player.currentItem?.status != .failed else { clear(); return nil }
        self.player = nil
        clear()
        player.cancelPendingPrerolls()
        return player
    }

    func clear() {
        generation = UUID()
        readiness = nil
        task?.cancel(); task = nil
        player?.cancelPendingPrerolls()
        player?.pause(); player?.replaceCurrentItem(with: nil); player = nil
        trackID = nil
    }
}
