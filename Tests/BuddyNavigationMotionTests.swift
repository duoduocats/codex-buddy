import Foundation
import CoreGraphics

@main struct BuddyNavigationMotionTests {
    static func check(_ condition:Bool,_ message:String,line:Int = #line) { if !condition { fatalError("\(message) at line \(line)") } }
    static func near(_ a:Double,_ b:Double,_ message:String,line:Int = #line) { check(a.isFinite && b.isFinite && abs(a-b)<0.000_001,message,line:line) }
    static func bounded(_ visual:BuddyNavigationMotion.VisualState,_ geometry:BuddyNavigationMotion.Geometry,line:Int = #line) {
        check(visual.center.isFinite && visual.width.isFinite && visual.stretch.isFinite,"Finite lens geometry",line:line)
        let allowance=BuddyNavigationMotion.Geometry.maximumLiftPerSide
        check(visual.width >= 0 && visual.center-visual.width/2 >= -allowance-0.000_001
              && visual.center+visual.width/2 <= geometry.width+allowance+0.000_001,"The lens has bounded visual overhang",line:line)
    }
    static func main() {
        check(!BuddyNavigationMotion.Sidebar.Press.isDrag(0) && !BuddyNavigationMotion.Sidebar.Press.isDrag(-3),
              "Click releases must show the destination without a page slide")
        check(BuddyNavigationMotion.Sidebar.Press.isDrag(4) && BuddyNavigationMotion.Sidebar.Press.isDrag(-4),
              "A vertical drag in either direction keeps its page transition")
        let began = Date(timeIntervalSinceReferenceDate:100)
        var tap = BuddyNavigationMotion.Sidebar.Press(at:CGPoint(x:44,y:44),time:began)
        tap.move(to:CGPoint(x:46,y:46))
        check(!tap.lifted(heldSince:nil),"A quick click with pointer jitter must not start a lift")
        check(tap.lifted(heldSince:began),"A stationary hold still lifts the glass")
        var next = BuddyNavigationMotion.Sidebar.Press(at:tap.start,time:began.addingTimeInterval(0.05))
        check(!next.lifted(heldSince:began),"A previous hold must not leak into the next click")
        next.move(to:CGPoint(x:44,y:40))
        check(next.lifted(heldSince:nil),"Vertical drag must lift without waiting")
        next.move(to:next.start)
        check(next.lifted(heldSince:nil),"Reversing direction must keep the held size")
        for height in [540.0, 600, 720, 1000] {
            let sidebar = BuddyNavigationMotion.Sidebar(height:height-114,count:5)
            let track = sidebar.geometry
            var previousDuration:TimeInterval = 0
            for steps in 1...4 {
                let distance=track.center(steps)-track.center(0)
                let duration=BuddyNavigationMotion.Sidebar.travelDuration(distance:distance,stride:track.stride)
                check(duration > previousDuration && duration <= 0.25,"Longer jumps have more travel time within a quarter second")
                if steps == 1 {check(duration < 0.14,"Adjacent clicks stay fast")}
                near(duration,BuddyNavigationMotion.Sidebar.travelDuration(distance:-distance,stride:track.stride),
                     "Up and down use identical timing")
                previousDuration=duration
            }
            let side = track.itemWidth
            check(side >= 76 && side <= 96 && track.width <= height-114,"All five tiles fit below the logo")
            for index in 0..<5 {
                let start = CGPoint(x:side/2,y:track.center(index))
                let press = sidebar.visual(start:start,location:start,reduceMotion:false)!
                check(press.previewIndex==index && press.width > side && press.width == press.height,
                      "Lift both dimensions of the pressed square without moving its center")
                check(sidebar.pull(start:start,location:start,reduceMotion:false) == .zero,
                      "A centered click does not drift")
                for sign in [-1.0,1.0] {
                    let edge = CGPoint(x:start.x+sign*side*0.45,y:start.y+sign*side*0.45)
                    let lean = sidebar.pull(start:edge,location:edge,reduceMotion:false)
                    check(lean.width*sign > 0 && lean.height*sign > 0 && abs(lean.width)<5 && abs(lean.height)<5,
                          "The visual lift follows the press without leaving its row")
                    check(sidebar.pull(start:edge,location:edge,reduceMotion:true) == .zero,
                          "Reduce Motion keeps the selected square centered")
                    let end = CGPoint(x:edge.x,y:edge.y-sign*(track.stride/2-1))
                    check(sidebar.visual(start:edge,location:end,reduceMotion:false)?.previewIndex==index,
                          "The visual pull must not move the selection threshold")
                }
                for destination in 0..<5 {
                    let end = CGPoint(x:side/2,y:track.center(destination))
                    let drag = sidebar.visual(start:start,location:end,reduceMotion:false)!
                    check(drag.previewIndex==destination && drag.width==press.width && drag.height==press.height,
                          "The vertical lens keeps one size in either direction")
                    near(drag.center,track.center(destination),"Vertical tracking follows the pointer")
                    let reduced = sidebar.visual(start:start,location:end,reduceMotion:true)!
                    check(reduced.width==side && reduced.height==side && reduced.previewIndex==destination,
                          "Reduce Motion removes the lift without disabling selection")
                }
                check(sidebar.visual(start:start,location:CGPoint(x:side+24,y:start.y),reduceMotion:false)==nil,
                      "Leaving the sidebar cancels a drag")
            }
            let gap = CGPoint(x:side/2,y:side+track.gap/2)
            check(sidebar.visual(start:gap,location:gap,reduceMotion:false)==nil,"Clicking blank space must not switch pages")
        }
        let g=BuddyNavigationMotion.Geometry(width:400,count:4)
        near(g.itemWidth,94,"Four equal items with six-point inset and four-point gaps")
        near(g.center(0),53,"First item center")
        near(g.center(3),347,"Last item center")
        check(g.index(at:101.9)==0 && g.index(at:102)==1,"Nearest-center hit testing includes the gap")
        check(BuddyNavigationMotion.clickIndex(at:260,width:400,count:4)==2,"Click picks nearest item")
        let motion=BuddyNavigationMotion(originalIndex:0,startLocationX:g.center(0),width:400,count:4)
        var previous=g.center(0)
        for step in 1...25 {
            let translation=Double(step)*g.stride/10
            let v=motion.visual(translationX:translation)
            near(v.center,g.center(0)+translation,"Drag remains fractional across several items")
            near(v.center-previous,g.stride/10,"No whole-segment snapping during the drag")
            previous=v.center;bounded(v,g)
        }
        let before=motion.visual(translationX:g.stride*1.49)
        let after=motion.visual(translationX:g.stride*1.51)
        near(after.center-before.center,g.stride*0.02,"Crossing a selection midpoint does not jump the lens")
        check(before.previewIndex==1 && after.previewIndex==2,"Visual item hint follows midpoint without changing geometry")
        for rail in [BuddyNavigationMotion.Geometry(width:510,count:3),.init(width:528,count:4)] {
            for index in 0..<rail.count {
                let center=rail.center(index)
                var press=BuddyNavigationMotion(originalIndex:index,startLocationX:center,width:rail.width,count:rail.count)
                let lifted=press.visual(translationX:0)
                near(lifted.center,center,"Pressing a tab keeps its center")
                check(lifted.width>rail.itemWidth,"The glass extends beyond both sides immediately, even at the ends")
                check(lifted.height > BuddyNavigationMotion.Geometry.tabHeight,"Press expands the glass vertically")
                for position in [-2*rail.width, -3, 0, 0.3, rail.stride/3, rail.stride, -rail.stride, 2*rail.width] {
                    let dragging=press.visual(translationX:position)
                    near(dragging.width,lifted.width,"Glass width stays fixed across stops, reversals and rail edges")
                    near(dragging.height,lifted.height,"Glass height stays fixed throughout the drag")
                    bounded(dragging,rail)
                }
                bounded(lifted,rail)
                check(press.release(translationX:0)==index,"A stationary press selects the same tab")
                near(press.visual(translationX:0).width,rail.itemWidth,"Release returns the lens to tab width")
                near(press.visual(translationX:0).height,BuddyNavigationMotion.Geometry.tabHeight,"Release returns the lens to tab height")
            }
        }
        check(motion.releasedIndex(translationX:g.stride*1.49)==1,"Release before the midpoint selects the nearer tab")
        check(motion.releasedIndex(translationX:g.stride*1.51)==2,"Release after the midpoint selects the nearer tab")
        for x in [-1_000_000.0,0,g.stride*1.5,1_000_000] { bounded(motion.visual(translationX:x),g) }
        let offsetGrab=BuddyNavigationMotion(originalIndex:1,startLocationX:g.center(1)-25,width:400,count:4)
        near(offsetGrab.visual(translationX:0).center,g.center(1),"Grabbing the selected lens edge preserves the initial center")
        near(offsetGrab.visual(translationX:17).center,g.center(1)+17,"Grab offset stays stable")
        let trackGrab=BuddyNavigationMotion(originalIndex:0,startLocationX:g.center(2),width:400,count:4)
        near(trackGrab.visual(translationX:11).center,g.center(2)+11,"Dragging from another part of the bar follows that touch")
        let reduced=BuddyNavigationMotion(originalIndex:0,startLocationX:g.center(0),width:400,count:4,reduceMotion:true)
        let simple=reduced.visual(translationX:g.stride*1.3)
        near(simple.stretch,1,"Reduce Motion removes stretch")
        near(simple.width,g.itemWidth,"Reduce Motion preserves item size")
        near(simple.height,BuddyNavigationMotion.Geometry.tabHeight,"Reduce Motion keeps the glass at tab height")
        near(reduced.visual(translationX:-100).center,g.center(0),"Reduce Motion has no leading overshoot")
        near(reduced.visual(translationX:10000).center,g.center(3),"Reduce Motion has no trailing overshoot")
        near(simple.center,motion.visual(translationX:g.stride*1.3).center,"Reduced motion keeps direct pointer tracking")
        // A parent driver updates its page only from a successful first release.
        var page=0,commits=0,drag=motion
        for x in [20.0,160,280,40,210] { _=drag.visual(translationX:x);check(page==0 && commits==0,"Dragging never commits selection") }
        if let target=drag.release(translationX:210),target != page {page=target;commits += 1}
        check(page==2 && commits==1,"Exactly one page commit on release")
        check(drag.release(translationX:0)==nil && drag.cancel()==nil,"Repeated completion cannot emit another commit")
        near(drag.visual(translationX:999).center,g.center(2),"Finished lens stays at its released target")
        var cancelled=BuddyNavigationMotion(originalIndex:1,startLocationX:g.center(1),width:400,count:4)
        page=1;commits=0
        for x in [120.0,-70,180,0] {_=cancelled.visual(translationX:x);check(page==1,"Back-and-forth drag does not change the parent page")}
        check(cancelled.cancel()==1,"Cancel gives the original visual target")
        check(page==1 && commits==0 && cancelled.release(translationX:180)==nil && cancelled.cancel()==nil,"Cancellation never commits a page and finishes once")
        near(cancelled.visual(translationX:180).center,g.center(1),"Cancelled lens returns to the original center")
        near(cancelled.visual(translationX:180).width,g.itemWidth,"Cancellation removes the lift")
        near(cancelled.visual(translationX:180).height,BuddyNavigationMotion.Geometry.tabHeight,"Cancellation restores tab height")
        for count in [0,1,4] {
            for width in [0.0,1,10,13,400,Double.nan,Double.infinity,-10] {
                let geometry=BuddyNavigationMotion.Geometry(width:width,count:count)
                var value=BuddyNavigationMotion(originalIndex:-99,startLocationX:.nan,width:width,count:count)
                for x in [Double.nan,Double.infinity,-Double.infinity,-500,0,500] {bounded(value.visual(translationX:x),geometry)}
                let target=value.release(translationX:100)
                check(count==0 ? target==nil : (target != nil && target! >= 0 && target! < count),"Empty/single/narrow/invalid inputs stay safe")
            }
        }
        let single=BuddyNavigationMotion(originalIndex:0,startLocationX:200,width:400,count:1)
        near(single.visual(translationX:200).center,200,"Single item stays centered")
        near(single.visual(translationX:200).stretch,1,"Single item never stretches")
        check(g.index(at:.nan)==nil && g.index(at:.infinity)==nil,"Invalid hit coordinates do not pick a page")
        let extreme=BuddyNavigationMotion(originalIndex:Int.max,startLocationX:Double.greatestFiniteMagnitude,width:Double.greatestFiniteMagnitude,count:Int.max,padding:.infinity,gap:.infinity)
        bounded(extreme.visual(translationX:Double.greatestFiniteMagnitude),extreme.geometry)
        print("Navigation motion tests passed: fixed held width and height across the rail, return to resting size, reduced motion and once-only selection")
    }
}
