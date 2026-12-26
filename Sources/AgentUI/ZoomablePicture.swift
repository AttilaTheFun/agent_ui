// The viewer's picture on Apple's SwiftUI: in a scroll view, so two fingers
// on a trackpad, a mouse's wheel and a finger on a phone all move what is
// zoomed into, as anywhere else in the system, and stop at its edges. The
// portable SwiftUI's is in ImageViewer, by gestures alone.

#if canImport(AppKit) || canImport(UIKit)
import SwiftUI

/// A picture that fills the room it is given: pinch to zoom where the
/// fingers are, scroll to move, double tap to zoom in and back out.
struct ZoomablePicture: View {
    let url: String
    @State private var zoom: CGFloat
    @State private var proportion: CGFloat?
    @State private var position = ScrollPosition(edge: .top)
    /// Where the content is scrolled to now.
    @State private var offset: CGPoint = .zero
    /// The zoom and the place a pinch, or a drag, began at.
    @State private var began: (zoom: CGFloat, offset: CGPoint)?
    /// Whether a pinch or a drag is under way. It is false again however one
    /// ends: `onEnded` isn't called for one the system takes (a call comes
    /// in), and the next would start from the old place.
    @GestureState private var gesturing = false

    init(url: String, zoom: CGFloat = 1) {
        self.url = url
        _zoom = State(initialValue: zoom)
    }

    var body: some View {
        GeometryReader { geo in
            let sizes = PictureZoom(room: geo.size, proportion: proportion)
            let picture = sizes.picture(at: zoom), content = sizes.content(at: zoom)
            ScrollView([.horizontal, .vertical]) {
                TranscriptImage(url: url, maxEdge: 0)
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { learn($0) }
                    .frame(width: picture.width, height: picture.height)
                    .frame(width: content.width, height: content.height)
                    .contentShape(Rectangle())
            }
            .scrollPosition($position)
            // Beside a mouse, a Mac's scrollers would take room from the picture.
            .scrollIndicators(.never)
            .scrollBounceBehavior(.basedOnSize, axes: [.horizontal, .vertical])
            .onScrollGeometryChange(for: CGPoint.self) { $0.contentOffset } action: { _, now in offset = now }
            .simultaneousGesture(pinch(sizes))
            #if os(macOS)
            // A mouse has no finger to scroll with: held down, it moves the
            // picture as a hand would.
            .simultaneousGesture(drag(sizes))
            #endif
            .onTapGesture(count: 2, coordinateSpace: .local) { point in
                show(zoom > 1 ? 1 : 2, keeping: point, from: (zoom, offset), sizes)
            }
            .onChange(of: gesturing) { _, now in if !now { began = nil } }
            // The picture stays in its room: enlarged, it would otherwise be
            // drawn over the bar and its buttons.
            .clipped()
        }
    }

    /// The picture's proportions, from the size it takes in its frame. Not
    /// again for a rounded pixel.
    private func learn(_ size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let found = size.width / size.height
        if let proportion, abs(found / proportion - 1) < 0.02 { return }
        proportion = found
    }

    private func show(_ scale: CGFloat, keeping point: CGPoint, from start: (zoom: CGFloat, offset: CGPoint), _ sizes: PictureZoom) {
        let scale = min(max(scale, PictureZoom.limits.lowerBound), PictureZoom.limits.upperBound)
        zoom = scale
        position.scrollTo(point: sizes.offset(keeping: point, from: start.offset, at: start.zoom, to: scale))
    }

    private func pinch(_ sizes: PictureZoom) -> some Gesture {
        MagnifyGesture()
            .updating($gesturing) { _, now, _ in now = true }
            .onChanged { value in
                let start = began ?? (zoom, offset)
                began = start
                show(start.zoom * value.magnification, keeping: value.startLocation, from: start, sizes)
            }
    }

    #if os(macOS)
    private func drag(_ sizes: PictureZoom) -> some Gesture {
        DragGesture()
            .updating($gesturing) { _, now, _ in now = true }
            .onChanged { value in
                let start = began ?? (zoom, offset)
                began = start
                position.scrollTo(point: sizes.held(CGPoint(x: start.offset.x - value.translation.width,
                                                            y: start.offset.y - value.translation.height), at: zoom))
            }
    }
    #endif
}
#endif
