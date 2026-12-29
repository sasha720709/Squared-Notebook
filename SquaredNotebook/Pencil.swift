import ObjectiveC
import PencilKit
import UIKit

/// What PencilKit has no switch for: the shadow of the tool under a Pencil in the air, and how
/// much a line answers to the hand. Both are changed inside of it, once, when the app starts.
/// If Apple renames something there, that part simply stays as Apple made it.
enum Pencil {
    /// How strongly the hand is felt: 1 is as Apple has it. Only a pen that is writing changes it.
    nonisolated(unsafe) static var power = 1.0
    /// The force of ordinary writing. It stays what it is, and what differs from it differs more.
    private static let usual = 0.75

    static let setUp: Void = {
        for name in ["toolShadowActive", "toolShadowActiveOutsideNotes", "toolShadowActiveOnOldPencils"] { never("PKHoverSettings", name) }
        never("PKTiledView", "toolShadowShouldBeActive")
        for name in ["toolShadowMaxOpacity", "toolShadowMaxOpacityInDrawingCanvas"] { nothing("PKHoverSettings", name) }
        // Should it still be drawn, it is behind a mask that lets nothing through.
        if let shadow = NSClassFromString("PKPencilShadowView") {
            let hide: @convention(block) (UIView) -> Void = { $0.layer.mask = CALayer() }
            class_addMethod(shadow, #selector(UIView.didMoveToWindow), imp_implementationWithBlock(hide), "v@:")
        }
        feel()
    }()

    private static func getter(_ type: String, _ name: String, giving kind: String) -> Method? {
        guard let type = NSClassFromString(type), let method = class_getInstanceMethod(type, NSSelectorFromString(name)) else { return nil }
        let given = method_copyReturnType(method)
        defer { free(given) }
        return String(cString: given) == kind && method_getNumberOfArguments(method) == 2 ? method : nil
    }

    private static func never(_ type: String, _ name: String) {
        guard let method = getter(type, name, giving: "B") else { return }
        let no: @convention(block) (AnyObject) -> Bool = { _ in false }
        method_setImplementation(method, imp_implementationWithBlock(no))
    }

    private static func nothing(_ type: String, _ name: String) {
        guard let method = getter(type, name, giving: "d") else { return }
        let zero: @convention(block) (AnyObject) -> Double = { _ in 0 }
        method_setImplementation(method, imp_implementationWithBlock(zero))
    }

    /// PencilKit asks each touch for its force. A light one gets lighter and a strong one stronger.
    private static func feel() {
        guard let method = getter("UITouch", "force", giving: "d") else { return }
        typealias Force = @convention(c) (UITouch, Selector) -> Double
        let selector = #selector(getter: UITouch.force), old = unsafeBitCast(method_getImplementation(method), to: Force.self)
        let new: @convention(block) (UITouch) -> Double = { touch in
            let force = old(touch, selector)
            guard power != 1, force > 0, touch.type == .pencil else { return force }
            return min(usual * pow(force / usual, power), max(touch.maximumPossibleForce, force))
        }
        method_setImplementation(method, imp_implementationWithBlock(new))
    }
}
