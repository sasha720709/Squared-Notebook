import PencilKit
import SwiftUI
import UIKit

/// "claude": the whole way from Claude through the cloud into the app and back. The cloud runs on this Mac, and
/// more/claude.mjs plays Claude. It says what to do next, and looks at what the app shows.
extension Try {
    func claude() async {
        let spot = URL(filePath: "/tmp/claude"), remote = Remote.shared
        UserDefaults.standard.set(true, forKey: "welcomed")
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        for key in ["remote", "remote.linked", "remote.leaving"] { UserDefaults.standard.removeObject(forKey: key) }
        First.shared.done()
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store)
        high = true
        for folder in store.folders(in: nil) { store.delete(.folder(folder.id)) }
        for one in store.notebooks { store.delete(.notebook(one.id)) }
        for one in store.documents { store.delete(.document(one.id)) }
        let physics = store.addFolder("Physics", in: nil), old = make(2, down: true), lecture = make(3, down: true)
        store.update(old) { $0.name = "Old" }
        store.update(lecture) { ($0.name, $0.folder) = ("Lecture 5", physics.id) }
        remote.begin(store, cloud, reading)
        let host = UIHostingController(rootView: AnyView(LibraryView().environment(store).environment(cloud).environment(icloud).environment(reading).environment(\.scenePhase, .active)))
        host.traitOverrides.activeAppearance = .active
        host.traitOverrides.horizontalSizeClass = Phone.here ? .compact : .regular
        addChild(host)
        host.view.frame = Phone.here ? CGRect(x: 0, y: 0, width: 393, height: 852) : view.bounds
        view.addSubview(host.view)
        host.didMove(toParent: self)
        await wait(1.5)
        remote.goal = .notebook(lecture, page: nil)
        await wait(2)
        for _ in 0..<600 where !FileManager.default.fileExists(atPath: spot.appending(path: "up").path) { await wait(0.2) }
        say("the app is there, \(Desk.opened.count) notebooks open")

        func shot(_ name: String) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            shots.append((name, UIGraphicsImageRenderer(size: host.view.bounds.size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) }))
        }
        var done = ""
        func tell() {
            let desk = Desk.opened.last, book = desk?.notebook.flatMap { store[$0] }
            func way(_ folder: UUID?, _ name: String) -> String { store.pathName(folder) + "/" + name }
            let all: [String: Any] = [
                "phase": done, "phone": Phone.here, "theme": ColorTheme.now.rawValue, "word": Home.shared.word?.text ?? "", "told": remote.deeds.count, "on": remote.on, "linked": remote.linked, "code": remote.code ?? "", "trouble": remote.trouble ?? "",
                "open": book?.name ?? "", "at": desk?.at ?? -1, "count": desk?.count ?? 0, "dark": desk?.dark ?? false,
                "size": [Double(desk?.strip.page?.size.width ?? 840), Double(desk?.strip.page?.size.height ?? 1188)], "signs": desk?.strip.page?.signs.count ?? 0,
                "marks": (desk?.remarks ?? []).map { mark in ["page": book?.pages.firstIndex(of: mark.page) ?? -1, "words": mark.words, "kind": mark.kind.rawValue, "box": [mark.box.minX, mark.box.minY, mark.box.width, mark.box.height].map { Double($0) }] as [String: Any] },
                "things": store.notebooks.map { way($0.folder, $0.name) } + store.documents.map { way($0.folder, $0.name) }, "folders": store.foldersTopDown.map(\.name),
            ]
            if let data = try? JSONSerialization.data(withJSONObject: all) { try? data.write(to: spot.appending(path: "state.json"), options: .atomic) }
        }
        for _ in 0..<6000 {
            if let next = try? String(contentsOf: spot.appending(path: "phase"), encoding: .utf8), next != done {
                let what = next.drop { $0 != " " }.dropFirst()
                switch what {
                case "on":
                    remote.turn(true)
                    await remote.newCode()
                case "another": await remote.newCode()
                case "off": remote.turn(false)
                case "lost":
                    // As on a new iPad: the settings came along, and the Keychain didn't.
                    Calls.secrets = [:]
                    remote.arrive()
                case "leave":
                    Calls.away = true
                    remote.leave()
                case "settings":
                    for (name, page) in [("Your AI", AnyView(YourAI())), ("connecting", AnyView(RemoteSettings()))] {
                        let one = UIHostingController(rootView: AnyView(NavigationStack { page }.environment(store).environment(cloud).environment(icloud).environment(reading)))
                        one.traitOverrides.activeAppearance = .active
                        one.traitOverrides.horizontalSizeClass = .compact
                        addChild(one)
                        one.view.frame = host.view.frame
                        view.addSubview(one.view)
                        one.didMove(toParent: self)
                        await wait(2)
                        let format = UIGraphicsImageRendererFormat()
                        format.scale = 2
                        shots.append((name, UIGraphicsImageRenderer(size: one.view.bounds.size, format: format).image { _ in one.view.drawHierarchy(in: one.view.bounds, afterScreenUpdates: false) }))
                        one.willMove(toParent: nil)
                        one.view.removeFromSuperview()
                        one.removeFromParent()
                    }
                case "home": remote.goal = .folder(physics.id)
                case "undo": Home.shared.word?.undo?()
                case "lecture": remote.goal = .notebook(lecture, page: 0)
                case "back":
                    Calls.away = false
                    remote.arrive()
                default: if what.hasPrefix("picture: ") { shot(String(what.dropFirst(9))) }
                }
                done = next
                if what == "end" { break }
            }
            tell()
            await wait(0.05)
        }
        tell()
        if let seen = UIImage(contentsOfFile: spot.appending(path: "seen.jpg").path) { shots.append(("what Claude sees, \(Int(seen.size.width)) x \(Int(seen.size.height))", seen)) }
    }
}
