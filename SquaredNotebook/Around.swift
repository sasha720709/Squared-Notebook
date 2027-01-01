import SwiftUI
import UIKit

/// Only for a test: what the focus looks for when the app closes, and ways around it.
enum Around {
    static let way = UserDefaults.standard.integer(forKey: "around")

    static func say(_ what: String) {
        guard let file = FileHandle(forWritingAtPath: "/tmp/night/notes.txt") else { return }
        file.seekToEndOfFile(); file.write(Data(("  focus: " + what + "\n").utf8)); try? file.close()
    }

    private static func parts(_ thing: AnyObject) -> String {
        var words: [String] = [], kind: AnyClass? = object_getClass(thing)
        while let now = kind, now != NSObject.self, words.count < 30 {
            var count: UInt32 = 0
            if let all = class_copyIvarList(now, &count) {
                for n in 0..<Int(count) {
                    let name = ivar_getName(all[n]).map { String(cString: $0) } ?? "?", type = ivar_getTypeEncoding(all[n]).map { String(cString: $0) } ?? "?"
                    guard type.hasPrefix("@"), type != "@?" else { continue }
                    let held = object_getIvar(thing, all[n]) as AnyObject?
                    words.append(name + "=" + (held.map { String(String(describing: $0).prefix(170)) } ?? "nil"))
                }
                free(all)
            }
            kind = class_getSuperclass(now)
        }
        return words.joined(separator: " ; ").replacingOccurrences(of: "\n", with: " ")
    }

    static func begin() {
        say("way \(way)")
        if way == 4, let old = class_getInstanceMethod(UIFocusSystem.self, #selector(UIFocusSystem.updateFocusIfNeeded)) {
            let none: @convention(block) (AnyObject) -> Void = { _ in }
            method_setImplementation(old, imp_implementationWithBlock(none))
        }
        guard let kind = NSClassFromString("_UIFocusContainerGuideImpl") else { return say("no such class") }
        let name = NSSelectorFromString("_searchForFocusRegionsInContext:")
        guard let method = class_getInstanceMethod(kind, name) else { return say("no such method") }
        say("kind \(method_getTypeEncoding(method).map { String(cString: $0) } ?? "?")")
        typealias Old = @convention(c) (AnyObject, Selector, AnyObject) -> UnsafeRawPointer?
        let old = unsafeBitCast(method_getImplementation(method), to: Old.self)
        let new: @convention(block) (AnyObject, AnyObject) -> UnsafeRawPointer? = { me, context in
            say("guide \(String(String(describing: me).prefix(200))) || \(parts(me))")
            return old(me, name, context)
        }
        method_setImplementation(method, imp_implementationWithBlock(new))
    }

    static func letGo() { if way == 1 { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) } }
}

/// Takes the list beside it out of the system that moves the focus.
struct Unfocused: UIViewRepresentable {
    final class Finder: UIView {
        override func didMoveToWindow() { super.didMoveToWindow(); look(); Task { look() } }
        override func layoutSubviews() { super.layoutSubviews(); look() }
        private func look() {
            guard window != nil else { return }
            var up: UIView? = superview
            while let now = up {
                if let list = find(now) { list.allowsFocus = false; list.remembersLastFocusedIndexPath = false; return }
                up = now.superview
            }
        }
        private func find(_ view: UIView) -> UICollectionView? {
            if let list = view as? UICollectionView { return list }
            for one in view.subviews { if let list = find(one) { return list } }
            return nil
        }
    }
    func makeUIView(context: Context) -> Finder { Finder() }
    func updateUIView(_ view: Finder, context: Context) {}
}

struct AroundIt: ViewModifier {
    func body(content: Content) -> some View {
        switch Around.way {
        case 1: content.onAppear { Around.letGo() }.onDisappear { Around.letGo() }
        case 2: content.background { Unfocused() }
        case 3: content.focusable(false)
        default: content
        }
    }
}
