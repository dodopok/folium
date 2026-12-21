import CoreGraphics
import Testing

@testable import Folium

struct BookcaseViewportTests {
    private let viewport = BookcaseViewport(size: CGSize(width: 390, height: 844), farBand: 210...627)

    private func isClose(_ lhs: CGPoint, _ rhs: CGPoint) -> Bool { hypot(lhs.x - rhs.x, lhs.y - rhs.y) < 0.01 }

    @Test(arguments: [0.25, 0.5, 1, 2] as [CGFloat])
    func `screen and world conversions are inverse`(zoom: CGFloat) {
        let camera = viewport.clamped(BookcaseCamera(x: 700, y: 300, zoom: zoom))
        let point = CGPoint(x: 120, y: 500)
        let world = viewport.worldPoint(point, camera: camera)
        #expect(isClose(viewport.screenPoint(world, camera: camera), point))
    }

    @Test func `from afar the whole bookcase fits its band`() {
        let camera = viewport.farCamera
        let top = viewport.screenPoint(CGPoint(x: 0, y: -BookcaseWorld.pileHeight), camera: camera)
        let size = BookcaseWorld.size
        let bottom = viewport.screenPoint(CGPoint(x: size.width, y: size.height), camera: camera)
        #expect(top.x >= 0 && bottom.x <= 390)
        #expect(top.y >= 205 && bottom.y <= 632)
    }

    @Test func `the camera never leaves the bookcase`() {
        let wild = viewport.clamped(BookcaseCamera(x: 99_999, y: -99_999, zoom: 50))
        #expect(wild.zoom == BookcaseViewport.maximumZoom)
        #expect(wild.x < BookcaseWorld.size.width)
        #expect(wild.y > -BookcaseWorld.pileHeight - 200)
    }

    @Test func `zooming keeps the point under the fingers`() {
        let camera = viewport.clamped(BookcaseCamera(x: 754, y: 380, zoom: 1))
        let finger = CGPoint(x: 200, y: 420)
        let zoomed = viewport.zoomed(camera, by: 1.4, around: finger)
        #expect(isClose(viewport.worldPoint(finger, camera: camera), viewport.worldPoint(finger, camera: zoomed)))
    }

    @Test func `each shelf is found at its own centre`() {
        for shelf in Bookcase.shelves {
            let frame = BookcaseWorld.frame(of: shelf)
            #expect(BookcaseWorld.shelf(at: CGPoint(x: frame.midX, y: frame.midY)) == shelf)
        }
        #expect(BookcaseWorld.shelf(at: CGPoint(x: -5, y: 40)) == nil)
        #expect(BookcaseWorld.top(at: CGPoint(x: 400, y: -20)) == ShelfID("B0"))
    }

    @Test func `interface fades with the distance`() {
        #expect(viewport.farOpacity(viewport.farCamera) == 1)
        #expect(viewport.nearOpacity(viewport.farCamera) == 0)
        let near = viewport.clamped(viewport.camera(facing: ShelfID("B2")))
        #expect(viewport.farOpacity(near) == 0)
        #expect(viewport.nearOpacity(near) == 1)
    }

    @Test func `flights start and end exactly where they should`() {
        let origin = viewport.farCamera
        let destination = viewport.clamped(viewport.camera(facing: ShelfID("D5")))
        let flight = CameraFlight(origin: origin, destination: destination, duration: 1)
        let start = flight.camera(at: 0)
        #expect(abs(start.x - origin.x) < 0.01 && abs(start.zoom - origin.zoom) < 0.0001)
        #expect(flight.camera(at: 1) == destination)
        #expect(flight.isFinished(at: 1) && !flight.isFinished(at: 0.5))
    }
}
