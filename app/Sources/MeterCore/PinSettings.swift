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

    /// Bottom-left corner of the window, or nil before the first drag.
    public var position: CGPoint? {
        didSet {
            store.set(position.map { Double($0.x) }, forKey: "positionX")
            store.set(position.map { Double($0.y) }, forKey: "positionY")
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

        let savedOpacity = store.object(forKey: "opacity") as? Double
        let range = PinSettings.opacityRange
        let opacityOrDefault = savedOpacity ?? PinSettings.defaultOpacity
        opacity = min(max(opacityOrDefault, range.lowerBound), range.upperBound)

        if let x = store.object(forKey: "positionX") as? Double,
           let y = store.object(forKey: "positionY") as? Double {
            position = CGPoint(x: x, y: y)
        } else {
            position = nil
        }
    }

    private func save(_ value: Any, _ key: String) {
        store.set(value, forKey: key)
        onChange?()
    }
}

/// Where to put the pinned window. `screens` are the usable screen areas, with
/// the main screen first. In macOS, y grows upward from the bottom.
public func pinnedWindowOrigin(saved: CGPoint?, size: CGSize, screens: [CGRect]) -> CGPoint {
    if let saved {
        // Keep the saved place only if the window's center is on a screen. It
        // may not be, for example after a monitor was unplugged.
        let center = CGPoint(x: saved.x + size.width / 2, y: saved.y + size.height / 2)
        if screens.contains(where: { $0.contains(center) }) { return saved }
    }
    guard let main = screens.first else { return .zero }
    let margin: CGFloat = 16
    return CGPoint(x: main.maxX - size.width - margin, y: main.maxY - size.height - margin)
}
