import PencilKit
import UIKit

// Pages below each other: each canvas is as large as the window and they all lie on top of each other, with insets as
// high as the whole sheet. Does their ink stay on the paper while one after the other is moved and zoomed?

func say(_ text: String) { print("Z W " + text); fflush(stdout) }

let page = CGSize(width: 840, height: 1188), room = CGSize(width: 840, height: 900), head = 60.0, slit = 14.0
let spots = stride(from: 60.0, to: 840, by: 120).flatMap { x in stride(from: 54.0, to: 1188, by: 120).map { CGPoint(x: x, y: $0) } }

final class Leaf: UIView, UIScrollViewDelegate {
    let canvas = PKCanvasView(), paper = UIView()
    var above = 0.0, beyond = 0.0

    init(_ index: Int, of count: Int) {
        super.init(frame: CGRect(origin: .zero, size: room))
        overrideUserInterfaceStyle = .light
        clipsToBounds = true
        (above, beyond) = (Double(index) * (page.height + slit), Double(count - 1 - index) * (page.height + slit))
        canvas.frame = bounds
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.contentInsetAdjustmentBehavior = .never
        paper.backgroundColor = .white
        paper.layer.anchorPoint = .zero
        paper.center = .zero
        paper.bounds = CGRect(origin: .zero, size: page)
        for spot in spots {
            let mark = CALayer()
            mark.frame = CGRect(x: spot.x - 16, y: spot.y - 16, width: 32, height: 32)
            mark.backgroundColor = UIColor(red: 1, green: 0.55, blue: 0.55, alpha: 1).cgColor
            paper.layer.addSublayer(mark)
        }
        canvas.insertSubview(paper, at: 0)
        canvas.drawing = PKDrawing(strokes: spots.map { spot in
            PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: (0..<6).map { step in
                PKStrokePoint(location: CGPoint(x: spot.x - 5 + Double(step) * 2, y: spot.y), timeOffset: Double(step) * 0.01, size: CGSize(width: 7, height: 7), opacity: 1, force: 1, azimuth: 0, altitude: 1)
            }, creationDate: .now))
        })
        canvas.minimumZoomScale = 0.3
        canvas.maximumZoomScale = 6
        addSubview(canvas)
    }

    required init?(coder: NSCoder) { fatalError() }

    func follow(_ near: Double, _ top: CGPoint) {
        if abs(canvas.zoomScale - near) > 0.00001 { canvas.zoomScale = near }
        let wide = page.width * near, high = page.height * near, side = max(0, (room.width - wide) / 2)
        paper.transform = CGAffineTransform(scaleX: near, y: near)
        canvas.contentSize = CGSize(width: wide, height: high)
        canvas.contentInset = UIEdgeInsets(top: head + above * near, left: side, bottom: 84 + beyond * near, right: side)
        let offset = CGPoint(x: top.x, y: top.y - head - above * near)
        if canvas.contentOffset != offset { canvas.contentOffset = offset }
    }
}

final class Try: UIViewController {
    let count = 60
    var leaves: [Leaf] = [], near = 1.0, top = CGPoint.zero, link: CADisplayLink?, steps: [() -> Void] = [], shots: [UIImage] = [], worst = 0.0, name = ""
    var seen = 0, inked = 0, far = 0.0, most = 0.0, slow = 0.0, all = 0.0, frames = 0

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        say("window \(view.window?.bounds.size ?? .zero) scale \(view.window?.screen.scale ?? 0)")
        view.backgroundColor = UIColor(red: 0.8, green: 0.85, blue: 1, alpha: 1)
        plan(0); plan(20)
        steps.append { self.finish() }
        link = CADisplayLink(target: self, selector: #selector(step))
        link?.add(to: .main, forMode: .common)
    }

    func put() {
        let start = CACurrentMediaTime()
        for leaf in leaves { leaf.follow(near, top) }
        let took = (CACurrentMediaTime() - start) * 1000
        slow = max(slow, took); all += took; frames += 1
    }

    func plan(_ first: Int) {
        for way in Way.allCases {
            steps.append {
                for leaf in self.leaves { leaf.removeFromSuperview() }
                self.leaves = (first..<first + 4).map { Leaf($0, of: self.count) }
                for leaf in self.leaves { self.view.addSubview(leaf) }
                (self.near, self.top) = (1, CGPoint(x: 0, y: Double(first) * (page.height + slit)))
                self.put()
            }
            rest(30)
            for step in 0..<20 { steps.append { self.top.y += 24; self.put() }; if step == 19 { rest(5) } }
            zoom(from: 1, to: 2.4)
            again(way, "\(way) in")
            zoom(from: 2.4, to: 0.6)
            again(way, "\(way) out")
        }
    }

    enum Way: String, CaseIterable { case nothing, away, scroll, animated, scrolls, hidden, drawing, size }

    func again(_ way: Way, _ name: String) {
        var began = 0.0, ended = false, last = ""
        steps.append {
            began = CACurrentMediaTime()
            for leaf in self.leaves {
                let canvas = leaf.canvas
                switch way {
                case .nothing: break
                case .drawing: canvas.drawing = canvas.drawing
                case .animated: canvas.setZoomScale(canvas.zoomScale * 1.002, animated: true)
                case .away: canvas.removeFromSuperview(); leaf.addSubview(canvas)
                case .scroll: canvas.contentOffset.y += 1; canvas.layoutIfNeeded(); canvas.contentOffset.y -= 1
                case .scrolls: canvas.setContentOffset(CGPoint(x: canvas.contentOffset.x, y: canvas.contentOffset.y + 1), animated: true)
                case .hidden: canvas.isHidden = true; DispatchQueue.main.async { canvas.isHidden = false }
                case .size: canvas.bounds.size.width -= 1; DispatchQueue.main.async { canvas.bounds.size.width += 1 }
                }
            }
            say("\(name): took \(String(format: "%.2f", (CACurrentMediaTime() - began) * 1000)) ms")
        }
        for _ in 0..<40 {
            steps.append {
                guard !ended else { return }
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                let image = UIGraphicsImageRenderer(bounds: CGRect(origin: .zero, size: room), format: format).image { _ in self.view.drawHierarchy(in: self.view.bounds, afterScreenUpdates: false) }
                let now = CACurrentMediaTime() - began, found = self.measure("", image)
                last = "\(found.inked) of \(found.seen), soft \(String(format: "%.2f", found.soft))"
                if found.inked == found.seen, found.soft < (self.near < 1 ? 0.9 : 0.4) { ended = true; say("\(name): sharp after \(Int(now * 1000)) ms, \(last)") }
                else if now > 3 { ended = true; say("\(name): not sharp after 3 s, \(last)") }
            }
            rest(3)
        }
        steps.append { if !ended { say("\(name): not sharp at the end, \(last)") } }
    }

    func zoom(from: Double, to: Double) {
        for step in 0..<40 {
            steps.append {
                let old = self.near, middle = CGPoint(x: 420, y: 480)
                self.near = from + (to - from) * Double(step + 1) / 40
                self.top.y = (self.top.y - head + middle.y) / old * self.near - middle.y + head
                self.top.x = self.near < 1 ? -(room.width - page.width * self.near) / 2 : (self.top.x + middle.x) / old * self.near - middle.x
                self.put()
            }
        }
    }

    func rest(_ frames: Int) { for _ in 0..<frames { steps.append {} } }

    func look(_ name: String, keep: Bool = false) {
        steps.append {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let image = UIGraphicsImageRenderer(bounds: CGRect(origin: .zero, size: room), format: format).image { _ in self.view.drawHierarchy(in: self.view.bounds, afterScreenUpdates: false) }
            if keep { self.shots.append(image) }
            self.measure(name, image)
        }
    }

    /// For every mark on the paper that is seen as a whole: is there ink in it, and is it in its middle?
    @discardableResult func measure(_ name: String, _ image: UIImage) -> (seen: Int, inked: Int, soft: Double) {
        let picture = image.cgImage!
        let wide = picture.width, high = picture.height
        var bytes = [UInt8](repeating: 0, count: wide * high * 4)
        CGContext(data: &bytes, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: wide * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.draw(picture, in: CGRect(x: 0, y: 0, width: wide, height: high))
        var seen = 0, inked = 0, sum = 0.0, most = 0.0, red = 0, softs = 0.0
        for leaf in leaves {
            for spot in spots {
                let at = CGPoint(x: spot.x * near - top.x, y: (spot.y + leaf.above) * near - top.y + head), half = 40 * near
                guard at.x > half, at.y > half, at.x < room.width - half, at.y < room.height - half else { continue }
                var many = 0.0, x = 0.0, y = 0.0, soft = 0.0, reds = 0, redX = 0.0, redY = 0.0
                for row in Int(at.y - half)..<Int(at.y + half) {
                    for column in Int(at.x - half)..<Int(at.x + half) {
                        let place = (row * wide + column) * 4, r = Int(bytes[place]), g = Int(bytes[place + 1])
                        if r >= 40, r < 235, g < 128 { soft += 1 }
                        if r < 90, g < 90 { many += 1; x += Double(column) + 0.5; y += Double(row) + 0.5 }
                        if r > 200, g < 190 || r < 90 { reds += 1; redX += Double(column) + 0.5; redY += Double(row) + 0.5 }
                    }
                }
                seen += 1
                if reds > 0 { red += 1 }
                guard many > 3 else { continue }
                inked += 1
                softs += soft / many
                let off = hypot(x / many - at.x, y / many - at.y)
                sum += off
                most = max(most, off)
            }
        }
        if !name.isEmpty { say("\(name): near \(String(format: "%.2f", near)), \(seen) marks, \(red) with paper, \(inked) with ink, off by \(String(format: "%.1f", sum / Double(max(inked, 1)))), at most \(String(format: "%.1f", most)), soft \(String(format: "%.2f", softs / Double(max(inked, 1))))") }
        return (seen, inked, softs / Double(max(inked, 1)))
    }

    @objc func step() {
        guard !steps.isEmpty else { return }
        steps.removeFirst()()
    }

    func finish() {
        link?.invalidate()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let columns = 4, small = CGSize(width: 420, height: 450), rows = (shots.count + columns - 1) / columns
        let sheet = UIGraphicsImageRenderer(size: CGSize(width: Double(columns) * (small.width + 10), height: Double(rows) * (small.height + 10)), format: format).image { _ in
            for (index, shot) in shots.enumerated() { shot.draw(in: CGRect(origin: CGPoint(x: Double(index % columns) * (small.width + 10), y: Double(index / columns) * (small.height + 10)), size: small)) }
        }
        let data = sheet.jpegData(compressionQuality: 0.7)!.base64EncodedString()
        for start in stride(from: 0, to: data.count, by: 4000) { print("P:" + data.dropFirst(start).prefix(4000)) }
        fflush(stdout)
        exit(0)
    }
}

final class Delegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        say("started")
        let window = UIWindow(frame: CGRect(origin: .zero, size: room))
        window.rootViewController = Try()
        window.makeKeyAndVisible()
        self.window = window
        return true
    }
}

_ = UIApplicationMain(CommandLine.argc, CommandLine.unsafeArgv, nil, NSStringFromClass(Delegate.self))
