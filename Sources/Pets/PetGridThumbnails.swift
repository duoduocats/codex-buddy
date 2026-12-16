import AppKit
import Combine

/// Geometry is shared with the grid. Test the artwork, not the caption or
/// SwiftUI's (potentially much larger) lazy layout buffer.
struct PetGridWindow: Equatable {
    static let gap: CGFloat = 16
    static let minimumWidth: CGFloat = 218
    static let caption: CGFloat = 63
    static func artwork(height:CGFloat) -> CGFloat {
        height < 440 ? 116 : 156
    }

    let visible: Range<Int>
    let ahead: Range<Int>
    let fast: Bool
    let moving: Bool

    func allowsDownload(sprite: Bool) -> Bool { !fast && !(moving && sprite) }

    init(rect: CGRect, speed: CGFloat, count: Int) {
        let artwork = Self.artwork(height:rect.height)
        let pitch = artwork + Self.caption + Self.gap
        let columns = max(1, Int((rect.width + Self.gap) / (Self.minimumWidth + Self.gap)))
        func index(_ row: CGFloat) -> Int { min(count, max(0, Int(row) * columns)) }
        let top = index(floor((rect.minY + pitch - artwork) / pitch))
        let end = index(ceil(rect.maxY / pitch))
        visible = top..<max(top,end)
        moving = abs(speed) > 30
        fast = abs(speed) > max(1_800, rect.height * 3)
        // Estimate the next 180 ms, with at most two extra rows. A fling
        // crosses a screen too quickly to justify speculative transfers.
        let distance = moving && !fast ? min(pitch * 2,abs(speed) * 0.18) : 0
        if speed > 0 {
            ahead = end..<index(ceil((rect.maxY + distance) / pitch))
        } else {
            ahead = index(floor((rect.minY - distance + pitch - artwork) / pitch))..<top
        }
    }
}

/// One scheduler per visible gallery. Scroll samples never publish into the
/// SwiftUI tree. Only the tile whose image arrived updates its local state.
@MainActor final class PetGridThumbnails: ObservableObject {
    let ready = PassthroughSubject<String,Never>()
    private weak var store: ThemeStoreModel?
    private var items = [PetTheme]()
    private var viewport = CGRect.zero
    private var sampledAt: TimeInterval = 0
    private var velocity: CGFloat = 0
    private var plan: PetGridWindow?
    private var settle: Task<Void,Never>?
    private var jobs = [String:Task<Void,Never>]()

    func display(_ themes:[PetTheme], store:ThemeStoreModel) {
        self.store = store
        items = themes
        plan = nil
        schedule()
    }

    func scroll(to rect:CGRect) {
        guard !rect.isEmpty,rect != viewport else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let dy = rect.minY - viewport.minY
        let elapsed = now - sampledAt
        let sample = dy / max(1.0/120, min(0.05,elapsed))
        if viewport.size != rect.size || rect.minY <= 0 { velocity = 0 }
        else if elapsed > 0.12 || sample * velocity <= 0 { velocity = sample }
        else { velocity = velocity * 0.35 + sample * 0.65 }
        viewport = rect
        sampledAt = now
        schedule()
        settle?.cancel()
        guard velocity != 0 else { return }
        settle = Task { [weak self] in
            do { try await Task.sleep(for:.milliseconds(95)) } catch { return }
            self?.velocity = 0
            self?.schedule()
        }
    }

    func stop() {
        settle?.cancel()
        for job in jobs.values { job.cancel() }
        jobs.removeAll()
        items = []
        store = nil
        plan = nil
        velocity = 0
    }

    private func schedule() {
        guard let store,store.visible,!viewport.isEmpty else { return }
        let next = PetGridWindow(rect:viewport,speed:velocity,count:items.count)
        guard plan != next else { return }
        plan = next
        var wanted = Set<String>()
        for range in [next.visible,next.ahead] {
            for theme in items[range] {
                guard let key = PetThumbnailLoader.key(for:theme) else { continue }
                wanted.insert(key)
                // Some sources require a full sprite sheet for a thumbnail.
                // Never fetch those speculatively or during continuous motion.
                guard jobs[key] == nil,next.allowsDownload(sprite:theme.previewIsSprite),
                      store.cachedThumbnail(for:theme) == nil else { continue }
                jobs[key] = Task { [weak self,weak store] in
                    guard !Task.isCancelled,let store,store.visible,
                          await store.thumbnail(for:theme) != nil,!Task.isCancelled else { return }
                    self?.ready.send(key)
                }
            }
        }
        for key in jobs.keys where !wanted.contains(key) {
            jobs.removeValue(forKey:key)?.cancel()
        }
    }
}
