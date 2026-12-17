import CoreGraphics
import Foundation
import Observation

/// Settings of the pinned window. Each change is saved right away in the app's
/// own preferences (UserDefaults), not in the state folder.
@Observable
public final class PinSettings {
    public static let opacityRange: ClosedRange<Double> = 0.1...1
    public static let defaultOpacity = 0.6

    // `didSet` runs after each change.
    public var isPinned: Bool { didSet { save(isPinned, "isPinned") } }
    public var opacity: Double { didSet { save(opacity, "opacity") } }
    public var fadesText: Bool { didSet { save(fadesText, "fadesText") } }
    public var isClickThrough: Bool { didSet { save(isClickThrough, "isClickThrough") } }

    public var blursBackground: Bool { didSet { save(blursBackground, "blursBackground") } }

    /// Top-left corner of the window, or nil before the first drag. The top
    /// stays in place when the height changes.
    public var topLeft: CGPoint? {
        didSet {
            store.set(topLeft.map { Double($0.x) }, forKey: "positionX")
            store.set(topLeft.map { Double($0.y) }, forKey: "positionTop")
        }
    }

    /// Called after a change that affects how the window looks or behaves.
    @ObservationIgnored public var onChange: (() -> Void)?
    @ObservationIgnored private let store: UserDefaults

    public init(store: UserDefaults) {
        self.store = store
        isPinned = store.bool(forKey: "isPinned")
        fadesText = store.bool(forKey: "fadesText")
        isClickThrough = store.bool(forKey: "isClickThrough")
        blursBackground = store.bool(forKey: "blursBackground")
        topLeft = PinSettings.readTopLeft(store)

        let savedOpacity = store.object(forKey: "opacity") as? Double
        let range = PinSettings.opacityRange
        let opacityOrDefault = savedOpacity ?? PinSettings.defaultOpacity
        opacity = min(max(opacityOrDefault, range.lowerBound), range.upperBound)
    }

    private static func readTopLeft(_ store: UserDefaults) -> CGPoint? {
        guard let x = store.object(forKey: "positionX") as? Double else { return nil }
        if let top = store.object(forKey: "positionTop") as? Double {
            return CGPoint(x: x, y: top)
        }
        // Older versions saved the bottom edge of a window 92 points high.
        guard let bottom = store.object(forKey: "positionY") as? Double else { return nil }
        return CGPoint(x: x, y: bottom + 92)
    }

    private func save(_ value: Any, _ key: String) {
        store.set(value, forKey: key)
        onChange?()
    }
}

/// Where to put the pinned window. Returns its bottom-left corner, as AppKit
/// expects. `topLeft` is the saved place. `screens` are the usable screen areas,
/// with the main screen first. In macOS, y grows upward from the bottom.
public func pinnedWindowOrigin(topLeft: CGPoint?, size: CGSize, screens: [CGRect]) -> CGPoint {
    if let topLeft {
        // Keep the saved place only if the top of the window is on a screen. It
        // may not be, for example after a monitor was unplugged. The test must
        // not use the height, because that changes with the number of sessions.
        let handle = CGPoint(x: topLeft.x + size.width / 2, y: topLeft.y - 20)
        if let screen = screens.first(where: { $0.contains(handle) }) {
            // Moves up if the window is too tall to fit below its top edge.
            return CGPoint(x: topLeft.x, y: max(screen.minY, topLeft.y - size.height))
        }
    }
    guard let main = screens.first else { return .zero }
    let margin: CGFloat = 16
    return CGPoint(x: main.maxX - size.width - margin, y: main.maxY - size.height - margin)
}
