import SwiftUI

/// The app set up by asking for it: the buttons, the look and the pens, from the AI inside a notebook or from Claude
/// outside. Everything else in the settings stays in the user's own hand: keys, accounts, where notebooks are kept and what
/// an AI may read. What was there before is always kept, so that it can be brought back exactly.
@MainActor
enum Tailor {
    // MARK: What there is to set up

    /// Everything that is switched or chosen, by the word the AI has for it.
    enum Knob: String, CaseIterable {
        case bar = "top_bar", side = "tools_side", number = "page_number_stays", glass
        case tabs, low = "tabs_below_buttons", size = "tabs_size", home = "home_button_beside_tabs"
        case theme, look = "light_or_dark", tongue = "app_language"
        case gestures = "finger_gestures", palm = "palm_rejection", pulls = "pull_to_add_page", opens = "open_imports"
        case exact = "hold_for_exact_shapes", pressure, touch = "pressure_sensitivity", beside = "answers_beside_page"

        enum Kind {
            case yes
            case one([String])
            /// From 0 to 100.
            case part
        }

        nonisolated var kind: Kind {
            switch self {
            case .side: .one(Dock.allCases.map(\.rawValue))
            case .size: .one(["small", "medium", "large"])
            case .theme: .one(ColorTheme.allCases.map(\.rawValue))
            case .look: .one(["automatic", "light", "dark"])
            case .tongue: .one(["automatic", "en", "ru", "he", "ar", "de", "fr", "es", "it"])
            case .glass, .touch: .part
            default: .yes
            }
        }

        nonisolated var about: String {
            switch self {
            case .bar: "Whether there is a solid bar across the top. Without one the buttons float over the page in glass"
            case .side: "On which side of the page the writing tools stand"
            case .number: "The page number and the zoom are always shown, and not only for a moment"
            case .glass: "How much of the page shines through the bar and the buttons: 0 is solid, 100 is clear"
            case .tabs: "A row of tabs for the open notebooks, as soon as there is more than one"
            case .low: "The tabs are below the buttons and not above them. Only with a top bar"
            case .size: "How large the tabs are"
            case .home: "The home button stands beside the tabs while there are some, and not among the other buttons"
            case .theme: "The colours of folders, signs and buttons. cyberpunk is always dark"
            case .look: "Whether the app itself is light or dark; automatic follows the device. The paper is set apart from it, with the tool for pages"
            case .tongue: "The language of the app; automatic follows the device. It is seen once the app was closed and opened again"
            case .gestures: "Tapping with two fingers undoes, with three redoes, twice with one fits the page"
            case .palm: "Only the Pencil writes, and the hand can rest on the page"
            case .pulls: "Pulling past the first or last page adds one"
            case .opens: "What is imported opens right away"
            case .exact: "A line, circle, rectangle or triangle held still at its end becomes exact"
            case .pressure: "The line of the pen gets wider the harder it is pressed"
            case .touch: "How much pressure does, from 0 to 100"
            case .beside: "In a notebook the AI opens beside the page, and not as a window over it"
            }
        }

        /// What the user reads.
        @MainActor var title: String {
            switch self {
            case .bar: String(localized: "Bar at the top")
            case .side: String(localized: "Side of the tools")
            case .number: String(localized: "Always show the page number")
            case .glass: String(localized: "Glass")
            case .tabs, .low, .size: String(localized: "Tabs")
            case .home: String(localized: "Home button beside the tabs")
            case .theme: String(localized: "Theme")
            case .look: String(localized: "Light or dark")
            case .tongue: String(localized: "Language")
            case .gestures: String(localized: "Finger gestures")
            case .palm: String(localized: "Palm rejection")
            case .pulls: String(localized: "Pull to add a page")
            case .opens: String(localized: "Open what I import")
            case .exact: String(localized: "Hold for exact shapes")
            case .pressure: String(localized: "Pressure")
            case .touch: String(localized: "Sensitivity")
            case .beside: String(localized: "Where the AI opens")
            }
        }

        @MainActor var key: String {
            switch self {
            case .bar: TopBar.solidKey
            case .side: Dock.key
            case .number: TopBar.staysKey
            case .glass: TopBar.glassKey
            case .tabs: Tabs.key
            case .low: Tabs.lowKey
            case .size: Tabs.sizeKey
            case .home: Tabs.homeKey
            case .theme: Themes.key
            case .look: Look.key
            case .tongue: Tailor.languages
            case .gestures: "gestures"
            case .palm: "palm"
            case .pulls: "pull.adds"
            case .opens: "import.opens"
            case .exact: Figure.key
            case .pressure: "pen.feels"
            case .touch: "pen.touch"
            case .beside: Desk.besideKey
            }
        }

        /// How it is until somebody changes it.
        @MainActor var usual: Any {
            switch self {
            case .side: Dock.top.rawValue
            case .size: Tabs.sizes[1]
            case .theme: ColorTheme.classic.rawValue
            case .look: Look.device.rawValue
            case .tongue: [String]()
            case .glass: 0.3
            case .touch: Pen.touch
            case .number, .low: false
            case .pressure: Pen.feels
            default: true
            }
        }

        /// An iPhone has no bar, no tabs and no pens.
        var onPhone: Bool { [.theme, .look, .tongue].contains(self) }

        /// What is kept for a word, or nil if there is no such one.
        @MainActor func value(_ said: Any) -> Any? {
            switch kind {
            case .yes: return said as? Bool ?? (said as? String).flatMap { ["on": true, "true": true, "off": false, "false": false][$0.lowercased()] }
            case .part: return (said as? NSNumber).map { min(max($0.doubleValue / 100, 0), 1) }
            case .one(let all):
                guard let word = (said as? String)?.lowercased(), let at = all.firstIndex(of: word) else { return nil }
                switch self {
                case .size: return Tabs.sizes[at]
                case .look: return Look.allCases[at].rawValue
                case .tongue: return at == 0 ? [String]() : [word]
                default: return word
                }
            }
        }

        /// The other way round.
        @MainActor func word(_ value: Any?) -> String {
            let now = value ?? usual
            switch kind {
            case .yes: return now as? Bool == true ? "on" : "off"
            case .part: return "\(Int(((now as? Double ?? 0) * 100).rounded()))" + (self == .glass && value == nil ? " (the usual look)" : "")
            case .one(let all):
                switch self {
                case .size: return all[Tabs.sizes.firstIndex(of: now as? Double ?? 1) ?? 1]
                case .look: return all[Look.allCases.firstIndex { $0.rawValue == now as? String } ?? 0]
                case .tongue: return (now as? [String])?.first ?? all[0]
                default: return now as? String ?? all[0]
                }
            }
        }
    }

    /// The buttons, by names that say what they do.
    nonisolated static let buttons: [(name: String, item: BarItem)] = [
        ("home", .home), ("pages", .pages), ("read", .read), ("pen", .pen), ("fountain_pen", .fountain), ("fineliner", .liner), ("pencil", .pencil), ("brush", .brush),
        ("highlighter", .marker), ("eraser", .eraser), ("lasso", .lasso), ("shape", .shape), ("ruler", .ruler), ("text", .text), ("note", .note), ("laser_pointer", .laser), ("tape", .tape), ("stickers", .sticker), ("timer", .timer), ("speech_to_text", .speech), ("comment", .comment),
        ("insert", .photo), ("add_page", .page), ("paper", .template), ("share", .share), ("ai", .ai), ("undo", .undo), ("redo", .redo), ("paste", .paste), ("bookmark", .bookmark),
        ("page_number", .number), ("zoom_level", .zoom), ("zoom_in", .closer), ("zoom_out", .away), ("show_all", .all), ("colours", .colours), ("widths", .widths),
    ]
    nonisolated static let places: [(name: String, zone: TopBar.Zone)] = [
        ("left", .left), ("tools", .middle), ("right", .right), ("below_left", .below), ("below_middle", .belowMiddle), ("below_right", .belowRight),
        ("bottom_left", .foot), ("bottom_middle", .footMiddle), ("bottom_right", .footRight),
    ]
    nonisolated static let kinds: [(name: String, kind: TopBar.Kind)] = [("notebook", .book), ("whiteboard", .board), ("canvas", .canvas)]
    /// What can be set about a tool that writes, takes away or points.
    nonisolated static let tools: [(name: String, tool: Tool)] = [
        ("pen", .pen), ("fountain_pen", .fountain), ("fineliner", .liner), ("pencil", .pencil), ("brush", .brush), ("highlighter", .marker), ("laser_pointer", .laser), ("eraser", .eraser), ("lasso", .lasso), ("tape", .tape),
    ]
    nonisolated static let erasers: [(name: String, kind: Eraser)] = [("touched", .part), ("whole_strokes", .stroke), ("highlighter_only", .light)]

    private static func item(_ said: Any?) -> BarItem? {
        let word = (said as? String ?? "").lowercased()
        return buttons.first { $0.name == word }?.item ?? BarItem(rawValue: word)
    }
    private static func name(_ item: BarItem) -> String { buttons.first { $0.item == item }?.name ?? item.rawValue }

    // MARK: What is kept

    fileprivate static let languages = "AppleLanguages"
    private static let pastKey = "setup.past"

    /// The language of the device is found under the same name: only what was chosen for this app counts.
    private static func kept(_ key: String) -> Any? {
        let value = key == languages ? (Tongue.chosen.isEmpty ? nil : [Tongue.chosen]) : UserDefaults.standard.object(forKey: key)
        // The editor of the bar writes this for the usual one.
        return (value as? Data)?.isEmpty == true ? nil : value
    }

    private static func same(_ one: Any?, _ other: Any?) -> Bool { (one as? NSObject) == (other as? NSObject) }

    private static func put(_ values: [String: Any], _ keys: some Sequence<String>) {
        for key in keys { if let value = values[key] { UserDefaults.standard.set(value, forKey: key) } else { UserDefaults.standard.removeObject(forKey: key) } }
        Themes.shared.read()
        // It writes down which one it is now, also if that is only the usual one.
        if keys.contains(Themes.key), values[Themes.key] == nil { UserDefaults.standard.removeObject(forKey: Themes.key) }
        Look.use()
        for desk in Desk.opened { desk.setUpAgain() }
    }

    /// What was changed at once, with everything as it was before. The last ones stay, also when the app is closed.
    @MainActor private struct Past {
        var id = UUID().uuidString
        /// What each is called. Some only go along with another one, and have no name.
        var keys: [String: String]
        var before: [String: Any]
        var after: [String: Any]

        var packed: [String: Any] { ["id": id, "keys": keys, "before": before, "after": after] }

        static var all: [Past] {
            get {
                (UserDefaults.standard.array(forKey: pastKey) as? [[String: Any]] ?? []).compactMap { one in
                    guard let id = one["id"] as? String, let keys = one["keys"] as? [String: String] else { return nil }
                    return Past(id: id, keys: keys, before: one["before"] as? [String: Any] ?? [:], after: one["after"] as? [String: Any] ?? [:])
                }
            }
            set { UserDefaults.standard.set(newValue.suffix(20).map(\.packed), forKey: pastKey) }
        }
    }

    /// Brings back what was there before one of the changes, or before the last. What the user has changed by hand since then
    /// stays as it is, and is named.
    @discardableResult static func back(_ id: String? = nil) -> (done: [String], left: [String])? {
        var all = Past.all
        guard let at = id == nil ? all.indices.last : all.firstIndex(where: { $0.id == id }) else { return nil }
        let past = all.remove(at: at), (mine, theirs) = past.keys.keys.reduce(into: ([String](), [String]())) { both, key in
            if same(kept(key), past.after[key]) { both.0.append(key) } else { both.1.append(key) }
        }
        Past.all = all
        put(past.before, mine)
        func names(_ keys: [String]) -> [String] { Set(keys.compactMap { past.keys[$0] }).filter { !$0.isEmpty }.sorted() }
        return (names(mine), names(theirs))
    }

    // MARK: Changing it

    /// What is asked for, before any of it is done.
    @MainActor private struct Draft {
        private(set) var values: [String: Any] = [:]
        private(set) var names: [String: String] = [:]
        /// What didn't work.
        var wrong: [String] = []

        func now(_ key: String) -> Any? { names[key] == nil ? Tailor.kept(key) : values[key] }
        mutating func set(_ key: String, _ value: Any?, _ name: String) {
            values[key] = value
            if names[key]?.isEmpty != false { names[key] = name }
        }
        func bar(_ kind: TopBar.Kind) -> TopBar { TopBar(now(kind.key) as? Data ?? Data(), kind) }
        mutating func set(_ bar: TopBar, _ kind: TopBar.Kind, _ name: String) {
            guard !bar.looks(like: self.bar(kind)) else { return }
            // Several buttons are told one by one.
            let before = names[kind.key].map { $0.components(separatedBy: ", ") } ?? []
            values[kind.key] = bar.looks(like: kind.usual) ? nil : bar.data
            names[kind.key] = (before + (before.contains(name) ? [] : [name])).joined(separator: ", ")
        }
    }

    /// Does all of it at once. `open` is what is on the screen. Returns what to tell the AI, and what to tell the user.
    /// `stays` hears what an Undo leaves alone, because it was changed by hand in the meantime.
    static func change(_ input: [String: Any], open: TopBar.Kind?, stays: @escaping @MainActor ([String]) -> Void = { _ in }) -> (said: String, deed: Deed?) {
        if input["back"] as? Bool == true {
            guard let (done, left) = back() else { return ("There is nothing to bring back: nothing was changed by asking.", nil) }
            return ((done.isEmpty ? "" : "As it was before the last change: \(done.joined(separator: ", ")). ") + (left.isEmpty ? "" : "Not brought back, because the user has changed it by hand since then: \(left.joined(separator: ", "))."), nil)
        }
        var draft = Draft()
        let word = (input["for"] as? String)?.lowercased(), some = word == "all" ? kinds.map(\.kind) : [kinds.first { $0.name == word }?.kind ?? open ?? .book]
        reset(input["usual"] as? [String] ?? [], some, &draft)
        if let layout = input["layout"] as? String { dress(layout, &draft) }
        for (name, said) in (input["settings"] as? [String: Any] ?? [:]).sorted(by: { $0.key < $1.key }) {
            guard let knob = Knob(rawValue: name) else { draft.wrong.append("There is no setting “\(name)”."); continue }
            guard knob.onPhone || !Phone.here else { draft.wrong.append("“\(name)” is only on the iPad."); continue }
            guard let value = knob.value(said) else { draft.wrong.append("“\(name)” can't be “\(said)”."); continue }
            if !same(value, draft.now(knob.key) ?? knob.usual) { draft.set(knob.key, knob == .tongue && (value as? [String])?.isEmpty == true ? nil : value, knob.title) }
        }
        let bars = input["buttons"] as? [[String: Any]] ?? [], pens = input["tools"] as? [[String: Any]] ?? [], colours = ["pen_colours", "highlighter_colours"].filter { input[$0] != nil }
        if Phone.here {
            if !bars.isEmpty || !pens.isEmpty || !colours.isEmpty || input["button_size"] != nil { draft.wrong.append("Buttons and pens are only on the iPad, and are set up there.") }
        } else {
            for one in bars { arrange(one, some, asked: word != nil, &draft) }
            if let size = (input["button_size"] as? NSNumber)?.doubleValue {
                for kind in some {
                    var bar = draft.bar(kind)
                    bar.resize(nil, to: fit(size))
                    draft.set(bar, kind, String(localized: "Size of all buttons"))
                }
            }
            for canvas in Set(some.map { $0 == .canvas }) {
                Kit.within(canvas) {
                    for one in colours { palette(input[one] as? [String] ?? [], light: one != "pen_colours", &draft) }
                    for one in pens { tool(one, &draft) }
                    for light in [false, true] { complete(light, &draft) }
                }
            }
        }
        return finish(draft, some, stays)
    }

    private static func finish(_ draft: Draft, _ some: [TopBar.Kind], _ stays: @escaping @MainActor ([String]) -> Void) -> (said: String, deed: Deed?) {
        let new = draft.names.filter { !same(kept($0.key), draft.values[$0.key]) }
        guard !new.isEmpty else { return ((draft.wrong + ["Nothing was changed: the rest is so already."]).joined(separator: "\n"), nil) }
        let before = new.keys.reduce(into: [String: Any]()) { $0[$1] = kept($1) }
        put(draft.values, new.keys)
        // As it really is now.
        let past = Past(keys: new, before: before, after: new.keys.reduce(into: [:]) { $0[$1] = kept($1) }), id = past.id
        Past.all.append(past)
        let names = Set(new.values.flatMap { $0.components(separatedBy: ", ") }).filter { !$0.isEmpty }.sorted()
        let said = (draft.wrong + ["Done, and seen at once: \(names.joined(separator: ", "))."]).joined(separator: "\n")
        return (said + "\n" + some.map { story($0) }.joined(separator: "\n") + "\n" + settings, Deed(sign: "slider.horizontal.3", text: Deed.told(names), names: names) {
            if let left = back(id)?.left, !left.isEmpty { stays(left) }
        })
    }

    private static func reset(_ names: [String], _ some: [TopBar.Kind], _ draft: inout Draft) {
        for name in names {
            if name == "buttons" { for kind in some { draft.set(kind.usual, kind, String(localized: "Buttons")) } } else if name == "tools" {
                for canvas in Set(some.map { $0 == .canvas }) {
                    Kit.within(canvas) {
                        for (_, tool) in tools where tool.coloured {
                            draft.set(Ink.key(tool), nil, tool.item.name)
                            if tool != .laser { draft.set(Pen.key(tool), nil, tool.item.name) }
                        }
                        for key in ["inks", "lights", "quick"] { draft.set(Kit.key(key), nil, "") }
                    }
                }
            } else if let knob = Knob(rawValue: name) { draft.set(knob.key, nil, knob.title) } else { draft.wrong.append("There is nothing called “\(name)” to set back.") }
        }
    }

    /// One of the arrangements, or the user's own from before. What they had arranged is put aside first.
    private static func dress(_ word: String, _ draft: inout Draft) {
        guard !Phone.here else { return draft.wrong.append("Layouts are only on the iPad.") }
        let own = draft.now(Familiar.ownKey) as? [String: Any], name = String(localized: "Layout"), now = Familiar.now { draft.now($0) }
        guard let new = Familiar(rawValue: word)?.values ?? (word == Familiar.own ? own : nil) else {
            return draft.wrong.append(word == Familiar.own ? "There is no layout of the user's own that was put aside." : "There is no layout “\(word)”.")
        }
        if now == nil { draft.set(Familiar.ownKey, Familiar.keys.reduce(into: [String: Any]()) { $0[$1] = draft.now($1) }, "") }
        for key in Familiar.keys where !same(new[key], draft.now(key)) { draft.set(key, new[key], name) }
    }

    private static func fit(_ percent: Double) -> Double { min(max(percent / 100, TopBar.sizes.lowerBound), TopBar.sizes.upperBound) }

    private static func arrange(_ one: [String: Any], _ some: [TopBar.Kind], asked: Bool, _ draft: inout Draft) {
        guard let item = item(one["button"]) else { return draft.wrong.append("There is no button “\(one["button"] ?? "")”. Buttons can't be invented.") }
        let name = name(item), away = one["do"] as? String == "remove"
        if away, item == .home { return draft.wrong.append("The way home can't be taken away, only moved.") }
        // One that means nothing on what is open may still be meant for notebooks, if that wasn't said.
        var some = some.filter { !$0.without.contains(item) }
        if some.isEmpty, !asked { some = [.book] }
        guard !some.isEmpty, !some[0].without.contains(item) else { return draft.wrong.append("“\(name)” means nothing there.") }
        for kind in some {
            var bar = draft.bar(kind)
            if away { bar.move(item, to: nil) } else {
                let before = one["side"] as? String == "before"
                if let near = Self.item(one["next_to"]), near != item, let spot = bar.place(of: near) {
                    // It leaves a gap where it was.
                    let gap = bar.place(of: item).map { $0.zone == spot.zone && $0.index < spot.index } == true ? 1 : 0
                    bar.move(item, to: spot.zone, at: spot.index - gap + (before ? 0 : 1))
                } else if let zone = places.first(where: { $0.name == one["place"] as? String })?.zone {
                    if before || one["side"] != nil || bar.place(of: item)?.zone != zone { bar.move(item, to: zone, at: before ? 0 : bar[zone].count) }
                } else if bar.place(of: item) == nil {
                    if kind.usual.place(of: item) != nil { bar.restore(item, from: kind.usual) } else {
                        let zone: TopBar.Zone = Tool(rawValue: item.rawValue) != nil || [.ruler, .sticker, .speech].contains(item) ? .middle : .right
                        bar.move(item, to: zone, at: bar[zone].count)
                    }
                    if one["next_to"] != nil { draft.wrong.append("“\(one["next_to"] ?? "")” isn't in the bar, so “\(name)” is where it usually is.") }
                }
                if let size = (one["size"] as? NSNumber)?.doubleValue { bar.resize(item, to: fit(size)) }
            }
            draft.set(bar, kind, item.name)
        }
    }

    // MARK: The tools

    /// As six letters, or nil if it is no colour.
    private static func colour(_ said: Any?) -> String? {
        let hex = (said as? String ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "# ")).uppercased()
        return hex.count == 6 && UInt32(hex, radix: 16) != nil ? hex : nil
    }

    private static func ink(_ tool: Tool, _ draft: Draft) -> String {
        let key = Ink.key(tool)
        return draft.now(key) as? String ?? (tool == .marker ? Ink.lights[0] : tool == .laser ? Laser.colors[0] : tool == .tape ? Tape.colours[1] : tool == .fountain ? Ink.all[1] : Ink.all[0])
    }

    private static func colours(_ light: Bool, _ draft: Draft) -> [String] { draft.now(Kit.key(light ? "lights" : "inks")) as? [String] ?? (light ? Ink.lights : Ink.first) }

    private static func palette(_ said: [String], light: Bool, _ draft: inout Draft) {
        var all: [String] = []
        for one in said { if let hex = colour(one), !all.contains(hex) { all.append(hex) } }
        guard !all.isEmpty else { return draft.wrong.append("Colours are given as six hex digits, such as 2338B8.") }
        if all != colours(light, draft) { draft.set(Kit.key(light ? "lights" : "inks"), all, (light ? Tool.marker : .pen).item.name) }
    }

    /// The colour in use can always be chosen: a notebook would add it by itself when it is opened.
    private static func complete(_ light: Bool, _ draft: inout Draft) {
        let key = Kit.key(light ? "lights" : "inks"), all = colours(light, draft), mine = (light ? [Tool.marker] : Tool.pens).filter { draft.names[Ink.key($0)] != nil || draft.names[key] != nil && ($0 == .pen || $0 == .marker) }
        let more = mine.map { ink($0, draft) }.reduce(into: [String]()) { if !all.contains($1), !$0.contains($1) { $0.append($1) } }
        if !more.isEmpty { draft.set(key, all + more, "") }
    }

    private static func tool(_ one: [String: Any], _ draft: inout Draft) {
        guard let (name, tool) = tools.first(where: { $0.name == one["tool"] as? String }) else { return draft.wrong.append("There is no tool “\(one["tool"] ?? "")” to set up.") }
        if let said = one["colour"] ?? one["color"] {
            if !tool.coloured { draft.wrong.append("“\(name)” has no colour.") } else if let hex = colour(said) {
                if hex != ink(tool, draft) {
                    draft.set(Ink.key(tool), hex, tool.item.name)
                    // It is also one of the three beside a squeezed Pencil.
                    var quick = draft.now(Kit.key("quick")) as? [String] ?? Array(Ink.first.prefix(3))
                    if tool.isPen, !quick.contains(hex), !quick.isEmpty {
                        quick[quick.count - 1] = hex
                        draft.set(Kit.key("quick"), quick, "")
                    }
                }
            } else { draft.wrong.append("“\(said)” is no colour. Give six hex digits, such as 2338B8.") }
        }
        if let width = (one["width"] as? NSNumber)?.doubleValue {
            if tool.coloured, tool != .laser {
                let range = Pen.widths(tool), new = min(max(width * 4, range.lowerBound), range.upperBound)
                if abs(new - width * 4) > 0.01 { draft.wrong.append("“\(name)” can be \(range.lowerBound / 4) to \(range.upperBound / 4) mm wide, so it is \(new / 4) now.") }
                if abs(new - (draft.now(Pen.key(tool)) as? Double ?? Pen.usual(tool))) > 0.01 { draft.set(Pen.key(tool), new, tool.item.name) }
            } else { draft.wrong.append("“\(name)” has no width in millimetres.") }
        }
        if tool == .eraser {
            if let at = ["small", "medium", "large"].firstIndex(of: one["size"] as? String ?? "") { draft.set(Kit.key("eraser"), Eraser.widths[at], tool.item.name) }
            if let kind = erasers.first(where: { $0.name == one["erases"] as? String })?.kind { draft.set(Kit.key("eraser.kind"), kind.rawValue, tool.item.name) }
        }
        if tool == .lasso, let free = one["freehand"] as? Bool { draft.set(Kit.key("lasso.free"), free, tool.item.name) }
    }

    // MARK: Telling how it is

    /// How everything is now, for the AI.
    static func story(open: TopBar.Kind?, only word: String? = nil) -> String {
        let one = kinds.first { $0.name == word }?.kind
        var parts = Phone.here ? [] : TopBar.Kind.allCases.filter { one == nil || $0 == one }.map { story($0) + ($0 == open ? "\nThis one is open now." : "") }
        parts.append(settings)
        // What the user sees has these names.
        let menu = String(localized: "Settings"), mind = String(localized: "Your AI")
        parts.append("""
        # Only by hand
        These can't be changed with a tool, so that a misunderstood sentence never does it. Tell the user where they are:
        - keys, models, and what the AI may read or organize by itself: \(menu) › \(mind) › \(Phone.here ? String(localized: "In Open Write") : String(localized: "In your notebook"))
        - where notebooks are kept, and the account: \(menu) › \(String(localized: "Your notebooks"))
        - the connection to Claude: \(menu) › \(mind) › \(String(localized: "In your Claude app"))
        - the languages of the handwriting\(OwnHand.offered ? ", and “\(String(localized: "Finish my lines"))”, which goes on with a line in the user's own handwriting" : ""): \(menu) › \(String(localized: "Handwriting"))
        """)
        return parts.joined(separator: "\n\n")
    }

    private static func story(_ kind: TopBar.Kind) -> String {
        guard !Phone.here else { return "" }
        let bar = TopBar.kept(kind), title = kinds.first { $0.kind == kind }?.name ?? ""
        var lines = ["# Buttons in a \(title)" + (kept(kind.key) == nil ? " (as they are from the start)" : " (arranged by the user)")]
        for (name, zone) in places where !bar[zone].isEmpty {
            lines.append("- \(name): " + bar[zone].map { Self.name($0.item) + (abs($0.size - 1) < 0.01 ? "" : " \(Int(($0.size * 100).rounded())) %") }.joined(separator: ", "))
        }
        lines.append("- not in use: " + bar.unused.filter { !kind.without.contains($0) }.map(name).joined(separator: ", "))
        // Whiteboards share them with notebooks.
        guard kind != .board else { return lines.joined(separator: "\n") }
        Kit.within(kind == .canvas) {
            let now = Draft()
            lines.append("Tools in a \(title)" + (kind == .book ? " and on a whiteboard:" : ":"))
            for (name, tool) in tools {
                switch tool {
                case .eraser: lines.append("- eraser: \(["small", "medium", "large"][Eraser.widths.firstIndex(of: kept(Kit.key("eraser")) as? Double ?? Eraser.widths[1]) ?? 1]), erases \(erasers.first { $0.kind == Eraser.kind }?.name ?? "")")
                case .lasso: lines.append("- lasso: \(UserDefaults.standard.bool(forKey: Kit.key("lasso.free")) ? "freehand" : "rectangle")")
                default: lines.append("- \(name): colour \(ink(tool, now))" + (tool != .laser ? ", \((Pen.width(tool) / 4 * 100).rounded() / 100) mm" : ""))
                }
            }
            lines.append("- pen_colours to choose from: \(colours(false, now).joined(separator: ", "))\n- highlighter_colours: \(colours(true, now).joined(separator: ", "))")
        }
        return lines.joined(separator: "\n")
    }

    private static var settings: String { "# Settings\n" + Knob.allCases.filter { $0.onPhone || !Phone.here }.map { "- \($0.rawValue): \($0.word(kept($0.key)))" }.joined(separator: "\n") }

    // MARK: What the AI is told that it can do

    nonisolated static let hands: [[String: Any]] = {
        func said(_ type: String, _ about: String) -> [String: Any] { ["type": type, "description": about] }
        func one(of all: [String], _ about: String) -> [String: Any] { ["type": "string", "enum": all, "description": about] }
        func many(_ one: [String: Any], _ about: String) -> [String: Any] { ["type": "array", "items": one, "description": about] }
        func thing(_ properties: [String: Any], _ required: [String] = []) -> [String: Any] { ["type": "object", "properties": properties, "required": required] }
        let some = kinds.map(\.name) + ["all"], knobs = Knob.allCases.reduce(into: [String: Any]()) { all, knob in
            all[knob.rawValue] = switch knob.kind {
            case .yes: said("boolean", knob.about)
            case .one(let words): one(of: words, knob.about)
            case .part: said("integer", knob.about)
            }
        }
        var settings = thing(knobs)
        settings["description"] = "Only those that change"
        return [
            ["name": "setup", "description": "Tells how the app is set up now: which buttons are where, which are not in use, the look, the tabs, the pens, and what the user can only change by hand. Look here first when the wish depends on how it is now.",
             "input_schema": thing(["for": one(of: some, "What to look at. Leave it out for everything")])],
            ["name": "customize", "description": "Sets up the app as the user wishes, seen at once: adds, moves and takes out buttons of the toolbar, and changes the look, the tabs, the gestures and the pens. Everything in one call. Only what the app has already can be chosen. A wish such as “for maths lectures” may take several changes: choose them yourself, and only what helps. Never undo with it what the user has arranged and didn't speak of.",
             "input_schema": thing([
                "for": one(of: some, "Whose buttons and tools. Each kind has buttons of its own; a canvas also has its own pens. Leave it out for what is open now, or for notebooks"),
                "buttons": many(thing([
                    "button": one(of: buttons.map(\.name), "Which one"), "do": one(of: ["put", "remove"], "put adds it, or moves it if it is there"),
                    "next_to": one(of: buttons.map(\.name), "The button it stands beside. Leave this and place out for its usual place"), "side": one(of: ["before", "after"], "Before or after that button, or at the beginning or the end of the place"),
                    "place": one(of: places.map(\.name), "left, tools and right are in the bar at the top. tools can stand at another side of the page, see tools_side. below_… hang under the bar, bottom_… lie at the bottom of the page"),
                    "size": said("integer", "In percent, from 70 to 160. Leave it out to keep it"),
                ], ["button", "do"]), "One after the other"),
                "layout": one(of: Familiar.allCases.map(\.rawValue) + [Familiar.own], "A whole arrangement at once, for people who are used to another notes app. one_bar: everything in one bar at the top, as it is from the start. two_rows: tabs and a bar with tools, and below it a row with the pens, their widths and colours. floating: no bar and no tabs, one short row of tools floating over the page. own: what the user had arranged before they took one of these. Asked to look like another app, take the nearest and call it a layout they may find familiar: never say that it is that app's or a copy of it, and don't imitate its colours. Everything else in the same call comes after it"),
                "button_size": said("integer", "The size of all buttons in percent, from 70 to 160"),
                "settings": settings,
                "tools": many(thing([
                    "tool": one(of: tools.map(\.name), "Which one"), "colour": said("string", "Six hex digits, as it looks on white paper, such as 2338B8"), "width": said("number", "In millimetres. The pen usually has 0.6, the highlighter 4.5"),
                    "size": one(of: ["small", "medium", "large"], "Only of the eraser"), "erases": one(of: erasers.map(\.name), "Only of the eraser: what it touches, whole strokes, or the highlighter alone"), "freehand": said("boolean", "Only of the lasso: drawn freely, and not as a rectangle"),
                ], ["tool"]), "How the pens and the other tools are"),
                "pen_colours": many(said("string", "Six hex digits"), "All colours to choose from for the pens, also those that stay"), "highlighter_colours": many(said("string", "Six hex digits"), "The same for the highlighter"),
                "usual": many(said("string", "buttons, tools, or the name of a setting"), "What goes back to how it is from the start. Only if the user wants that"),
                "back": said("boolean", "Brings back exactly what was there before the last change made with this tool. Alone, without anything else"),
             ])],
        ]
    }()
}

extension Deed {
    /// What was set up is told by the names of the settings.
    static func told(_ names: [String]) -> String {
        names.count < 4 ? String(localized: "Changed: \(names.joined(separator: ", "))") : String(localized: "Settings changed: \(names.count)")
    }

    /// Two changes of the setup for one question are told, and taken back, as one: the later one first.
    func with(_ next: Deed) -> Deed {
        let all = (names ?? []) + (next.names ?? []).filter { names?.contains($0) != true }
        return Deed(sign: next.sign, text: Self.told(all), names: all) { [back] in
            next.back?()
            back?()
        }
    }
}

extension Shelf {
    func setup(_ input: [String: Any]) -> String { Tailor.story(open: front, only: input["for"] as? String) }

    func customize(_ input: [String: Any]) async -> String {
        // Not under a pen that is just writing.
        for _ in 0..<100 where Desk.opened.contains(where: \.writing) { try? await Task.sleep(for: .seconds(0.1)) }
        guard !Task.isCancelled else { return "Stopped. Nothing was changed." }
        let (said, deed) = Tailor.change(input, open: front) { [did] left in
            did(Deed(sign: "hand.raised", text: String(localized: "You have changed this yourself since then, so it stays as it is: \(left.joined(separator: ", "))")))
        }
        if let deed { did(deed) }
        return said
    }

    /// What is on the screen.
    private var front: TopBar.Kind? { Desk.opened.last.map { $0.board ? .board : $0.canvas ? .canvas : .book } }
}

/// What Claude set up from outside, told over the open page, where it is seen. Anything else waits for the home screen.
struct SetUpWord: View {
    @State private var deed: Deed?
    @Environment(\.scenePhase) private var phase

    var body: some View {
        // Read first, or nothing would be heard of later ones.
        let count = Remote.shared.setUps
        ZStack {
            if let deed {
                HStack(spacing: 2) {
                    Text(deed.text).lineLimit(2)
                    if let back = deed.back {
                        Button {
                            self.deed = nil
                            back()
                        } label: { Text("Undo").fontWeight(.semibold).padding(.horizontal, 10).frame(minHeight: 44).contentShape(Rectangle()) }
                            .buttonStyle(.plain).foregroundStyle(.tint)
                    }
                }
                .font(.subheadline)
                .padding(.leading, 16).padding(.trailing, deed.back == nil ? 16 : 6).frame(minHeight: 44)
                .modifier(Glass(shape: Capsule(), steady: true))
                .asRead()
                .transition(.opacity.combined(with: .scale(scale: 0.95)))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("set-up")
            }
        }
        .animation(.smooth(duration: 0.3), value: deed?.id)
        .task(id: [count, phase == .active ? 1 : 0]) {
            if phase == .active, let new = Remote.shared.setUp() { deed = deed.map { $0.with(new) } ?? new }
            guard deed != nil, (try? await Task.sleep(for: .seconds(12))) != nil else { return }
            deed = nil
        }
    }
}
