/// Whether Messages is still moving the extension's window: opening it, or switching between the
/// compact and expanded styles. A move is shown being played only once the window has settled, so
/// that it is not missed while the window slides into place.
///
/// Counted rather than a flag, because Messages may begin a transition before the last has ended.
@MainActor
final class PresentationSettling {
    private var transitions = 0
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func begin() {
        transitions += 1
    }

    func end() {
        transitions = max(0, transitions - 1)
        guard transitions == 0 else { return }
        let settled = waiting
        waiting.removeAll()
        settled.forEach { $0.resume() }
    }

    /// Returns at once if nothing is moving.
    func wait() async {
        guard transitions > 0 else { return }
        await withCheckedContinuation { waiting.append($0) }
    }
}
