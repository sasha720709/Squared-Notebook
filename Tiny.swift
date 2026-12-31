import SwiftUI
import UIKit

/// The top of a notebook without a bar, as small as it can be: what does the system's clock look like over the paper?
let words = ProcessInfo.processInfo.arguments
func has(_ word: String) -> Bool { words.contains(word) }
func tell(_ text: String) { FileHandle.standardError.write(Data(("Z T " + text + "\n").utf8)) }

@main
struct Tiny: App {
    @State private var way: [Int] = []
    var body: some Scene {
        WindowGroup {
            NavigationStack(path: $way) {
                Color(white: 0.5).navigationTitle("Library")
                    .navigationDestination(for: Int.self) { _ in Book() }
            }
            .task {
                for scene in UIApplication.shared.connectedScenes {
                    for window in (scene as? UIWindowScene)?.windows ?? [] { window.overrideUserInterfaceStyle = has("dark") ? .dark : has("light") ? .light : .unspecified }
                }
                try? await Task.sleep(for: .seconds(0.5))
                way = [1]
                try? await Task.sleep(for: .seconds(2))
                tell()
            }
        }
    }

    @MainActor func tell() {
        guard let root = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first?.rootViewController else { return }
        func list(_ one: UIViewController, _ depth: Int) {
            tell(String(repeating: "  ", count: depth) + "\(type(of: one))".prefix(60) + " style \(one.preferredStatusBarStyle.rawValue) hidden \(one.prefersStatusBarHidden) child \(one.childForStatusBarStyle.map { "\(type(of: $0))".prefix(40) } ?? "none")")
            for next in one.children { list(next, depth + 1) }
        }
        list(root, 0)
        if let bar = root.view.window?.windowScene?.statusBarManager { tell("the manager says style \(bar.statusBarStyle.rawValue), hidden \(bar.isStatusBarHidden), height \(bar.statusBarFrame.height), safe \(root.view.window?.safeAreaInsets.top ?? 0)") }
    }
}

struct Book: View {
    @State private var still = false
    @State private var black = false
    @Environment(\.colorScheme) private var scheme
    private var desk: Color { scheme == .dark ? .black : Color(white: 0.965) }

    var body: some View {
        ZStack {
            Sheet(paper: has("night") || black ? .black : .white).ignoresSafeArea()
            if has("fade") {
                Color.clear.frame(height: 6)
                    .background { LinearGradient(colors: [desk, desk.opacity(0.75), desk.opacity(0)], startPoint: .top, endPoint: .bottom).ignoresSafeArea(edges: .top) }
                    .frame(maxHeight: .infinity, alignment: .top)
                    .allowsHitTesting(false)
            }
            if has("column") { HStack(spacing: 0) { Spacer(minLength: 0); Color(white: 0.11).frame(width: 372) }.ignoresSafeArea() }
            if has("drawer") { HStack(spacing: 0) { Color(white: 0.11).frame(width: 320); Spacer(minLength: 0) }.ignoresSafeArea() }
        }
        .background(desk.ignoresSafeArea())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarVisibility(.hidden, for: .navigationBar)
        .statusBarHidden(still)
        .persistentSystemOverlays(still ? .hidden : .automatic)
        .task {
            if has("again") {
                try? await Task.sleep(for: .seconds(0.6))
                still = true
                try? await Task.sleep(for: .seconds(0.8))
                still = false
            }
            if has("turns") {
                try? await Task.sleep(for: .seconds(1))
                black = true
                try? await Task.sleep(for: .seconds(1))
                black = false
            }
        }
    }
}

/// A page in a scroll view, as in the app: white from the top of the screen, or with a gap above it.
struct Sheet: UIViewRepresentable {
    var paper: UIColor
    func makeUIView(context: Context) -> UIScrollView {
        let view = UIScrollView(), page = UIView()
        view.contentInsetAdjustmentBehavior = .never
        if #available(iOS 26, *) { view.topEdgeEffect.isHidden = true }
        page.tag = 7
        view.addSubview(page)
        view.backgroundColor = UIColor { $0.userInterfaceStyle == .dark ? .black : UIColor(white: 0.965, alpha: 1) }
        return view
    }
    func updateUIView(_ view: UIScrollView, context: Context) {
        let page = view.viewWithTag(7)!
        page.backgroundColor = paper
        page.frame = CGRect(x: has("narrow") ? 260 : 0, y: has("gap") ? 13.3 : 0, width: has("narrow") ? 512 : 2000, height: 3000)
        view.contentSize = CGSize(width: 1000, height: 3000)
    }
}
