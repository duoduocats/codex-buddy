import Foundation
import CoreGraphics

// Selection belongs to the page host. This value only describes the lens while
// dragging and emits one final index when a gesture ends successfully.
struct BuddyNavigationMotion: Equatable {
    struct Geometry: Equatable {
        let width:Double
        let count:Int
        let padding:Double
        let gap:Double
        let itemWidth:Double
        var stride:Double { itemWidth + gap }
        static let tabHeight = 48.0
        static let heldLensHeight = 64.0
        // The glass may extend past the rail's ends when held. Its visual
        // allowance does not change the tab widths or the rail's hit area.
        static let maximumLiftPerSide = 22.0

        init(width:Double,count:Int,padding:Double = 6,gap:Double = 4) {
            self.width=width.isFinite ? max(0,width) : 0
            self.count=max(0,count)
            self.padding=min(padding.isFinite ? max(0,padding) : 0,self.width/2)
            let inner=max(0,self.width-2*self.padding)
            // Very narrow bars still get nonnegative item/gap geometry.
            self.gap=self.count > 1 ? min(gap.isFinite ? max(0,gap) : 0,inner/(2*Double(self.count)-1)) : 0
            self.itemWidth=self.count > 0 ? max(0,(inner-self.gap*Double(self.count-1))/Double(self.count)) : 0
        }
        func center(_ index:Int) -> Double {
            guard count > 0 else { return width/2 }
            let first=padding+itemWidth/2,last=max(first,width-padding-itemWidth/2)
            let value=first+Double(min(max(0,index),count-1))*stride
            return value.isFinite ? min(last,max(first,value)) : last
        }
        func clampedCenter(_ locationX:Double) -> Double {
            guard count > 0 else { return width/2 }
            return locationX.isFinite ? min(center(count-1),max(center(0),locationX)) : center(0)
        }
        func index(at locationX:Double) -> Int? {
            guard count > 0,locationX.isFinite else { return nil }
            guard count > 1,stride > 0 else { return 0 }
            if locationX <= center(0) { return 0 }
            if locationX >= center(count-1) { return count-1 }
            let nearest=((locationX-center(0))/stride).rounded(.toNearestOrAwayFromZero)
            return min(count-1,max(0,Int(exactly:nearest) ?? count-1))
        }
    }
    struct VisualState: Equatable {
        let center:Double
        let width:Double
        let height:Double
        // Horizontal scale relative to one item.
        let stretch:Double
        let previewIndex:Int?
    }
    enum Phase:Equatable { case dragging,released,cancelled }

    let geometry:Geometry
    let originalIndex:Int?
    let startLocationX:Double
    let reduceMotion:Bool
    private let anchorCenter:Double
    private var endIndex:Int?
    private(set) var phase:Phase = .dragging

    init(originalIndex:Int,startLocationX:Double,width:Double,count:Int,reduceMotion:Bool = false,padding:Double = 6,gap:Double = 4) {
        let geometry=Geometry(width:width,count:count,padding:padding,gap:gap)
        self.geometry=geometry
        self.originalIndex=geometry.count > 0 ? min(max(0,originalIndex),geometry.count-1) : nil
        self.reduceMotion=reduceMotion
        let originalCenter=geometry.center(self.originalIndex ?? 0)
        self.startLocationX=startLocationX.isFinite ? startLocationX : originalCenter
        // Keep the grab offset when a drag starts inside the selected lens.
        // A drag starting elsewhere in the bar follows its own touch position.
        if abs(self.startLocationX-originalCenter) <= geometry.itemWidth/2 {
            anchorCenter=originalCenter
        } else {
            anchorCenter=geometry.clampedCenter(self.startLocationX)
        }
    }
    private func trackingCenter(translationX:Double) -> Double {
        let translation=translationX.isFinite ? translationX : 0
        let candidate=anchorCenter+translation
        if candidate.isFinite { return geometry.clampedCenter(candidate) }
        return translation > 0 ? geometry.center(geometry.count-1) : geometry.center(0)
    }
    func visual(translationX:Double) -> VisualState {
        if phase != .dragging {
            let target=phase == .cancelled ? originalIndex : endIndex
            return .init(center:geometry.center(target ?? 0),width:geometry.itemWidth,height:Geometry.tabHeight,stretch:1,previewIndex:target)
        }
        let center=trackingCenter(translationX:translationX)
        let lifts = !reduceMotion && geometry.count > 1
        // Hold a single size from press through drag. Pointer motion only
        // changes the center, even near the ends of the rail.
        let lift = lifts ? min(geometry.itemWidth * 0.09, Geometry.maximumLiftPerSide) : 0
        let width = geometry.itemWidth + 2 * lift
        let stretch=geometry.itemWidth > 0 ? max(1,width/geometry.itemWidth) : 1
        let height = lifts && geometry.itemWidth > 0 ? Geometry.heldLensHeight : Geometry.tabHeight
        return .init(center:center,width:width,height:height,stretch:stretch,previewIndex:geometry.index(at:center))
    }
    func releasedIndex(translationX:Double) -> Int? {
        // Snap to the nearest tab at the last displayed center.
        geometry.index(at:trackingCenter(translationX:translationX))
    }
    mutating func release(translationX:Double) -> Int? {
        guard phase == .dragging else { return nil }
        endIndex=releasedIndex(translationX:translationX)
        phase = .released
        return endIndex
    }
    mutating func cancel() -> Int? {
        guard phase == .dragging else { return nil }
        phase = .cancelled
        return originalIndex
    }
    static func clickIndex(at locationX:Double,width:Double,count:Int,padding:Double = 6,gap:Double = 4) -> Int? {
        Geometry(width:width,count:count,padding:padding,gap:gap).index(at:locationX)
    }
}

extension BuddyNavigationMotion {
    /// Use the bottom rail's one-dimensional tracking along the sidebar's Y axis.
    /// The enlarged square is visual only and never changes the button spacing.
    struct Sidebar {
        let geometry: Geometry

        // Limit peak speed on long jumps without slowing adjacent clicks.
        // A reversal uses only the distance left from the displayed position.
        static func travelDuration(distance: CGFloat, stride: CGFloat) -> TimeInterval {
            let rows = min(4, abs(distance) / max(1, stride))
            return 0.084 + 0.04 * rows
        }

        // A click only moves the selection. Hold or drag to pick it up.
        // Once picked up, reversing through the start point must not drop it.
        struct Press {
            static func isDrag(_ distance: CGFloat) -> Bool { abs(distance) > 3 }

            let began: Date
            let start: CGPoint
            private(set) var location: CGPoint
            private(set) var moved = false

            init(at start: CGPoint, time: Date) {
                self.start = start
                location = start
                began = time
            }

            mutating func move(to point: CGPoint) {
                location = point
                moved = moved || Self.isDrag(point.y - start.y)
            }

            func lifted(heldSince: Date?) -> Bool { moved || heldSince == began }
        }

        init(height: Double, count: Int) {
            let gap = 10.0
            let n = Double(max(1,count))
            let side = min(88, max(0, floor((height - gap * (n-1)) / (2*n)) * 2))
            geometry = Geometry(width:side*n + gap*(n-1),count:count,padding:0,gap:gap)
        }

        // Pull slightly toward the grab point, without shifting hit testing
        // or changing which row wins at the midpoint of a drag.
        func pull(start:CGPoint,location:CGPoint,reduceMotion:Bool) -> CGSize {
            guard !reduceMotion, let index = geometry.index(at:start.y) else { return .zero }
            let limit = geometry.itemWidth * 0.055
            func lean(_ distance:Double) -> Double { min(limit,max(-limit,distance * 0.12)) }
            return CGSize(width:lean(location.x - geometry.itemWidth/2),
                          height:lean(start.y - geometry.center(index)))
        }

        func visual(start:CGPoint,location:CGPoint,reduceMotion:Bool) -> VisualState? {
            guard let index = geometry.index(at:start.y),
                  abs(start.y - geometry.center(index)) <= geometry.itemWidth/2,
                  location.x >= -12, location.x <= geometry.itemWidth + 12,
                  location.y >= -12, location.y <= geometry.width + 12 else { return nil }
            let movement = BuddyNavigationMotion(originalIndex:index,startLocationX:start.y,
                width:geometry.width,count:geometry.count,reduceMotion:reduceMotion,padding:0,gap:geometry.gap)
            let value = movement.visual(translationX:location.y - start.y)
            return VisualState(center:value.center,width:value.width,height:value.width,
                               stretch:value.stretch,previewIndex:value.previewIndex)
        }
    }
}
