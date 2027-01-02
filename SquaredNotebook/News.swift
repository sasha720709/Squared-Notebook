import SwiftUI

/// What the last updates have brought. Opens by itself once after an update, and stays in the settings.
struct News: View {
    struct Change: Identifiable {
        let sign: String
        let title: LocalizedStringResource
        let text: LocalizedStringResource
        var id: String { title.key }
    }

    /// In the App Store there is one short list for every version, not one for each build that testers had.
    static let updates: [[Change]] = Edition.store ? versions : builds

    /// The lists of the App Store. Version 1.0 counted 22. New ones go to the end.
    private static let versions: [[Change]] = Array(repeating: [], count: 22) + [
        [
            Change(sign: "cloud", title: "Your notebooks in your own AI", text: "Connect the Claude you already talk to. It runs on your own plan, without an API key."),
            Change(sign: "square.and.pencil", title: "The AI works on your page", text: "Ask for a table, a text, a comment or a circle around something. Undo takes it back."),
            Change(sign: "mic", title: "The round button gets it done", text: "Hold the round button at the lower right and say what to find, open, move or type up. It is there once an AI is set up."),
            Change(sign: "sidebar.left", title: "Your files over the page", text: "Swipe in from the left edge of the screen, and your files slide over the notebook."),
            Change(sign: "face.smiling", title: "New tools for your bar", text: "Stickers, a timer, speech to text, colours, widths, and tape that hides an answer until you tap it. Add them in Appearance, under “Arrange the buttons”."),
            Change(sign: "text.bubble", title: "Comments", text: "Tap a place on the page and write. Add the button in Appearance, under “Arrange the buttons”."),
            Change(sign: "lasso", title: "Circle it, tap it, move it", text: "Draw a circle around something with the pen, then tap the circle."),
            Change(sign: "chart.bar", title: "What is used is counted", text: Tally.words),
        ],
    ]

    /// One list for every build with something that testers would not find by themselves. New ones go to the end.
    private static let builds: [[Change]] = [
        [
            Change(sign: "hand.tap", title: "Undo with two fingers", text: "Tap the page with two fingers to undo, and with three to redo."),
            Change(sign: "hand.point.up.left", title: "Tools under your finger", text: "If you write with a Pencil, hold one finger on the page. Colours, the eraser and Paste open right there."),
            Change(sign: "eraser", title: "Erase whole strokes", text: "Tap the eraser again to choose how it erases."),
            Change(sign: "photo.on.rectangle", title: "More ways to add photos", text: "Paste several at once, or drag them onto the page."),
        ],
        [
            Change(sign: "text.magnifyingglass", title: "Search finds your handwriting", text: "Without an AI, and in Hebrew too. In Settings, choose what your handwriting is in."),
            Change(sign: "cpu", title: "A free AI on your iPad", text: "Download Qwen in Settings. It works offline and costs nothing."),
            Change(sign: "arrow.uturn.backward", title: "Steadier undo", text: "Tapping quickly with two fingers no longer closes the app."),
        ],
        [
            Change(sign: "hand.draw", title: "Tools on any side", text: "Drag the tools to the left, the right or the bottom of the page. They turn and stay there."),
            Change(sign: "paintpalette", title: "Your own colours", text: "Tap the pen or the highlighter again: set the width, add colours with the plus, take them away with the minus."),
            Change(sign: "squareshape.split.3x3", title: "Choose the paper", text: "Blank, dots, squares or lines, in gray or blue. It is in the menu of the page button."),
            Change(sign: "eraser", title: "See the eraser", text: "Its circle now shows when it takes whole strokes too."),
            Change(sign: "plus.rectangle.portrait", title: "Add pages in the pages view", text: "Tap the plus below the small pages."),
        ],
        [
            Change(sign: "sidebar.right", title: "The AI beside the page", text: "It comes in from the right, and the page makes room. The button next to the X makes it a window again."),
            Change(sign: "arrow.left.arrow.right", title: "Choose who answers, right there", text: "Tap the name above the chat to take Claude, Gemini or Qwen."),
            Change(sign: "scribble.variable", title: "Write across the AI window", text: "What you write lands on the page below, and a trace of it shows where. Then it fades."),
            Change(sign: "gearshape", title: "Shorter settings", text: "Everything about the AI is behind one row: the keys, who answers, and the AI on this device."),
            Change(sign: "cpu", title: "Qwen on more iPads", text: "A smaller one runs on iPads with 4 GB of memory too, such as the iPad Air 4."),
        ],
        [
            Change(sign: "wand.and.stars", title: "Organize starts at once", text: "Say how you want it, or say nothing and the AI decides. No plan to go through, and one tap undoes it."),
            Change(sign: "person.2", title: "A model for each job", text: "Under “Your AI”: one model answers your questions, another does everything else. Or choose for each job."),
            Change(sign: "character.bubble", title: "Your handwriting languages", text: "In Settings, choose your language from a menu, and add more if you write in several."),
        ],
        [
            Change(sign: "menubar.rectangle", title: "The bar is back", text: "Or not, as you like. In the menu on the left, under Appearance, you choose, and put each button where you want it."),
            Change(sign: "arrow.uturn.backward", title: "Undo and redo below the bar", text: "On the left, in the middle, on the right, or in the bar itself. Below it, they go away while you write."),
            Change(sign: "eraser", title: "One circle for the eraser", text: "It goes with your Pencil, and none stays behind."),
            Change(sign: "app.badge", title: "A new icon", text: "A page with eyes, light or dark like your home screen. It no longer changes with the AI."),
        ],
        [
            Change(sign: "pencil.tip", title: "Pressure while you write", text: "The line gets wider under your Pencil at once, and stays as you saw it."),
            Change(sign: "square.on.circle", title: "Hold for exact shapes", text: "Draw a line, a circle, a rectangle or a triangle and keep the pen still at the end. Then move it to change the size, and lift it."),
            Change(sign: "checkmark.circle", title: "Select several", text: "Hold a notebook, a folder or a file and tap Select. Then tap the others, and move or delete them all at once."),
            Change(sign: "slider.horizontal.3", title: "Appearance", text: "In the menu on the left: the buttons, the pen, the highlighter and the finger gestures, for all your notebooks."),
        ],
        [
            Change(sign: "menubar.rectangle", title: "With a bar or without", text: "Switch it right in Appearance. With a bar, you can drag the tools to any side too."),
            Change(sign: "ruler", title: "More to put where you want", text: "The page number, the zoom level, zoom buttons and a ruler. You find them in Appearance, under “Arrange the buttons”."),
            Change(sign: "hand.tap", title: "Tap twice to fit the page", text: "With one finger. The page is as wide as the screen again."),
            Change(sign: "circle.lefthalf.filled", title: "More in Appearance", text: "How much shines through the bar, palm rejection, and pulling to add a page."),
        ],
        [
            Change(sign: "icloud", title: "Your notebooks stay", text: "They are saved to your own iCloud. If you delete the app and install it again, they come back. You can switch it off in Settings."),
            Change(sign: "text.cursor", title: "Select printed text", text: "In a PDF or in slides, hold a finger on a word. Pull the knobs to take more, then copy it or ask the AI about it."),
            Change(sign: "highlighter", title: "Straight highlights", text: "Keep the highlighter still at the end of a line, and it becomes straight."),
            Change(sign: "book.closed", title: "Names by themselves", text: "While “Organize quick notes by itself” is on, a note without a name gets one from the AI when you close it."),
        ],
        [
            Change(sign: "pencil.and.outline", title: "More to write with", text: "A pencil, a fountain pen, a fineliner and a brush. Each keeps its own colour and width."),
            Change(sign: "rays", title: "A laser pointer", text: "For presenting: nothing of it stays on the page. While you read, your Pencil points too, and a tap brings the bar back."),
        ],
        [
            Change(sign: "arrow.up.and.down", title: "Scroll sideways or downwards", text: "Each notebook has one way, for writing and for reading. Change it in the menu of the page button, at the top right."),
            Change(sign: "rectangle.portrait.rotate", title: "Portrait or landscape", text: "Turn a page in the same menu, and new ones after it lie the same way. What is on it stays."),
            Change(sign: "plus.square.on.square", title: "New notebooks ask first", text: "For their pages, which way they scroll, and a cover. They remember what you chose last."),
            Change(sign: "books.vertical", title: "Covers", text: "Eight patterns in seven colours. For a notebook you have, hold it and tap Cover."),
            Change(sign: "character.cursor.ibeam", title: "Tap a name to change it", text: "Right below a notebook, a folder or a file."),
            Change(sign: "paintpalette", title: "Canvas", text: "A plain white page to sketch on, in the plus menu. It has a pencil, a brush, a fountain pen, shapes and an eraser, and remembers their colours and widths apart from your notebooks."),
            Change(sign: "square.and.arrow.down", title: "Move from GoodNotes", text: "Bring in all your notebooks at once, with their folders. How it works is in Settings. A zip of PDFs from any other app works too, under Import."),
        ],
        [
            Change(sign: "menubar.rectangle", title: "Every tool is in the bar", text: "All pens, shapes, the ruler, text, notes and the laser pointer. In a narrow window the tools move to a row of their own. If you have arranged your bar yourself, it stays as it is: in Appearance, under “Arrange the buttons”, Reset brings the new one."),
        ],
        [
            Change(sign: "globe", title: "Open Write in your language", text: "It is now in English, Russian, Hebrew, Arabic, German, French, Spanish and Italian, and follows your iPad. You can choose another one in Settings."),
        ],
        [
            Change(sign: "iphone", title: "Your notebooks on your iPhone", text: "Through your own iCloud, without another sign-in. On the iPhone you read them, ask about them, scan and import."),
            Change(sign: "icloud", title: "No more Google Drive", text: "Everything is kept on this device and in your iCloud. If you used Drive, what is only there is brought over, and nothing on your Drive is changed."),
        ],
        [
            Change(sign: "paintbrush", title: "Colour themes", text: "Mint, blue, purple, orange, rose, sand or Cyberpunk: the folders, the signs and the buttons take the colour. The pages stay white."),
            Change(sign: "slider.horizontal.3", title: "Customize is now Appearance", text: "In the menu on the left. The themes and light or dark are there too, together with the buttons and the pen."),
        ],
        [
            Change(sign: "square.and.arrow.down", title: "Move from Notability too", text: "In Settings, the steps for Notability are now next to those for GoodNotes."),
        ],
        [
            Change(sign: "moon", title: "Dark paper", text: "Next to gray and blue, for every kind of page. Black ink becomes white there, and black again on white paper."),
            Change(sign: "squareshape.split.3x3", title: "Paper is in the page menu", text: "Tap the page button, then Paper. The bar you start with has no button of its own for it any more, but you can put one there."),
            Change(sign: "menubar.arrow.down.rectangle", title: "Swipe buttons out of the bar", text: "In Appearance, under “Arrange the buttons”. Swipe one down, or let go of it over the page, and it is put away. Swipe it up, and it is back."),
        ],
        [
            Change(sign: "cpu", title: "Choose your private AI", text: "Under “Your AI”, there is now a larger Qwen that reads handwriting better, and Gemma by Google. Both need 8 GB of memory. Keep several and choose which one works."),
        ],
        [
            Change(sign: "slider.horizontal.below.rectangle", title: "Your buttons stay in place", text: "How you arranged the buttons, and whatever else you set up in Appearance, is now saved to your iCloud too. If you delete the app and install it again, it comes back."),
            Change(sign: "hand.wave", title: "A welcome notebook", text: "Five pages to try things out on, and what we plan to add. To get it, tap “Show the welcome again” in Settings, then “Start”."),
        ],
        [
            Change(sign: "rectangle.on.rectangle", title: "Tabs", text: "Open notebooks stand in a row at the top, as soon as there is more than one. Tap one to go there, swipe to see all, and hold one to close the others. In Appearance you can move the row, change its size or turn it off."),
            Change(sign: "house", title: "Home takes you to the folder", text: "One tap, and you are in the folder of your notebook. The list of the last notebooks is gone from there."),
        ],
        [
            Change(sign: "square.and.arrow.up", title: "In the share menu for PDFs", text: "In another app, tap Share, then Open Write, and the PDF or the slides are saved. They become a notebook as soon as you open the app."),
        ],
        [
            Change(sign: "rectangle.topthird.inset.filled", title: "Tabs in the shape of tabs", text: "The open one now runs into the bar. The home button stands in the same row while there are tabs. If you want it back among the buttons, switch that off in Appearance."),
        ],
        [
            Change(sign: "key", title: "DeepSeek and Kimi", text: "Two more AIs that you can use with your own key. Add it under “Your AI”."),
        ],
        [
            Change(sign: "square.and.arrow.up", title: "Share from the home screen", text: "Hold a notebook, a file or a folder and tap Share. Notebooks go out as PDFs, to Telegram or any other app. Select several to send them together."),
            Change(sign: "wand.and.stars", title: "Ask the AI to do it", text: "From inside a notebook: “Type up this notebook, short, without the examples”, “Open the lecture on graphs” or “Put this into Algorithms”. What it made or moved is shown below the answer, with Undo."),
            Change(sign: "scope", title: "The AI points at the place", text: "Ask it to check your page. It lights up the places it means, with an arrow and a few words, over your notes and never in them. Tap one and it is gone."),
            Change(sign: "cloud", title: "Claude sees your page", text: "In Settings, tap “Your AI”, then “In your Claude app”. Then write “check” in the Claude app: it looks at the page you have open here, answers there, and points at the places on your page."),
            Change(sign: "arrow.uturn.backward", title: "Swipe back to the folder above", text: "On the home screen, swipe sideways over your files. From a folder that lies in no other, it leads to Main."),
        ],
        [
            Change(sign: "lasso", title: "Circle it, tap it, move it", text: "Draw a circle around something with the pen, then tap the circle. What is inside is selected: move it, copy it or ask about it. If you hold the pen on the circle, you can move it right away."),
            Change(sign: "doc.badge.plus", title: "Pages at the beginning", text: "Pull past the first page and let go, and there is a new one before it. It is the same as at the end."),
            Change(sign: "folder.badge.plus", title: "Choose where shared files go", text: "Share a PDF or slides from another app and tap Open Write. Now you can change the name, pick the folder, add the pages to the notebook you opened last, or let the AI find the right place."),
            Change(sign: "clock.badge.checkmark", title: "Claude works while the app is closed", text: "Ask it in the Claude app to make, move or rename notebooks. It is done as soon as you open Open Write, and you can undo it."),
        ],
        [
            Change(sign: "sidebar.left", title: "Your files over the page", text: "Swipe in from the left edge of the screen, and your files slide over the notebook. Swipe once more for the folders. If the pages scroll downwards and you write with a Pencil, you can swipe with a finger anywhere on the page."),
        ],
        [
            Change(sign: "externaldrive.badge.icloud", title: "Google Drive, if you prefer it", text: "In Settings, under “Your notebooks”, you choose where they are kept: in your iCloud, on your Google Drive, or only on this device. The app sees only the files on your Drive that it has put there itself."),
            Change(sign: "lock.icloud", title: "Your notebooks in the Open Write cloud", text: "You can also keep them with us now. Sign in with Apple or Google, and they come back on every device and take no space in your iCloud. If Claude is connected, it can read them while the app is closed."),
        ],
        [
            Change(sign: "slider.horizontal.3", title: "Set up the app by asking", text: "Tell the AI in a notebook, or Claude if it is connected: “I need a ruler”, “Get rid of the tabs” or “A thinner blue pen”. You see it at once, and Undo brings everything back exactly as it was."),
            Change(sign: "mic", title: "Talk to it on your iPhone", text: "Hold the round button at the lower right and say what to find, open, move or type up. It is there once an AI is set up."),
            Change(sign: "sidebar.left", title: "Swipe for the menu", text: "On Main, swipe to the right over your files, and the menu comes in from the left. Swipe to the left, and it is gone. In a folder, a swipe to the right goes back to the folder above."),
        ],
        [
            Change(sign: "sparkles", title: "One place for your AI", text: "In Settings, under “Your AI”: the one in your notebook, and the one in your Claude app."),
            Change(sign: "mic", title: "The round button, on the iPad too", text: "At the lower right of the home screen. Hold it and say what to find, open, move or type up. “Tidy up my files” does what Organize did."),
        ],
        [
            Change(sign: "arrow.right.circle", title: "The round button gets it done", text: "Ask it for something, and it goes straight to the page or folder. Let it name or tidy up, and it tells you in a few words what is where now, with Undo. Only a question gets an answer in text."),
            Change(sign: "key", title: "ChatGPT", text: "Use it with your own key. Add it under “Your AI”."),
        ],
        [
            Change(sign: "face.smiling", title: "New tools for your bar", text: "Stickers, a timer, speech to text, colours, widths, and tape that hides an answer until you tap it. Add them in Appearance, under “Arrange the buttons”."),
            Change(sign: "rectangle.3.group", title: "What are you used to?", text: "Choose a layout in Appearance, or ask the AI for one. What you have arranged yourself is kept."),
            Change(sign: "book.closed", title: "Ask for a cover", text: "Say “a landscape notebook with a blue cover”. If you don’t name one, the AI takes the one you use most."),
            Change(sign: "iphone", title: "In your Claude app, from your iPhone too", text: "Claude finds, reads and tidies up what is there. In Settings, under “Your AI”."),
            Change(sign: "trash", title: "The AI can delete", text: "Ask it to. Files now stay in the trash for 30 days too, as notebooks do."),
        ],
        [
            Change(sign: "graduationcap", title: "Homework from Moodle", text: "For Ben-Gurion University, in Settings under Moodle. New homework appears on the main page, and a tap makes it a notebook. Or ask the AI for the syllabus of a course."),
        ],
        [
            Change(sign: "doc.richtext", title: "Better typed documents", text: "Drawings, coloured tables, and translations that look like the original."),
            Change(sign: "arrow.left.arrow.right", title: "Homework in your order", text: "Drag one to another place."),
        ],
        [
            Change(sign: "play.rectangle", title: "Slides come by themselves", text: "New lecture slides from Moodle wait on the main page. Tap them to write on them, and they move to the folder of their course."),
            Change(sign: "graduationcap", title: "Moodle at your university", text: "In Settings, under Moodle: choose your university, or type the address of its Moodle."),
        ],
        [
            Change(sign: "text.bubble", title: "Comments", text: "Tap a place on the page and write. Add the button in Appearance, under “Arrange the buttons”."),
            Change(sign: "checkmark.seal", title: "Your teacher's feedback", text: "A homework that was checked comes back to the main page with its grade. Tap it, and what your teacher wrote stands in your notebook as comments."),
        ],
        [
            Change(sign: "square.and.pencil", title: "The AI works on your page", text: "Ask for a table, a text, a comment or a circle around something. Undo takes it back."),
            Change(sign: "pencil.and.list.clipboard", title: "Worksheets to write on", text: "Ask for exercises, and they come as new pages."),
        ],
        [
            Change(sign: "creditcard", title: "Try the subscription", text: "The last row in Settings. It costs no real money."),
            Change(sign: "chart.bar", title: "What is used is counted", text: Tally.words),
        ],
        [
            Change(sign: "iphone.radiowaves.left.and.right", title: "Knock two devices together", text: "Open “Bump test” in Settings on both of them, and try whether they find each other."),
        ],
        [
            Change(sign: "signature", title: "Write like me", text: "The AI can write in your own hand when you ask."),
            Change(sign: "text.append", title: "Finish my lines", text: "Turn it on in Settings, under Handwriting. Pause while you write, and the rest appears faintly. Tap it to keep it."),
        ],
        [
            Change(sign: "signature", title: "Your handwriting, without a sample", text: "The app learns it from what you write, in each notebook by itself."),
            Change(sign: "equal", title: "Sums are finished too", text: "Write 2 + 2 = and pause. Turn on “Finish my lines” in Settings, under Handwriting."),
        ],
    ]

    /// How many of the updates are known already.
    var known = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                ForEach(Self.updates.dropFirst(known).reversed().flatMap { $0 }) { change in
                    HStack(alignment: .top, spacing: 16) {
                        Image(systemName: change.sign).font(.title2).foregroundStyle(.tint).frame(width: 38)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(change.title).font(.headline)
                            Text(change.text).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: 520, alignment: .leading)
            .padding(28)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("What's new").navigationBarTitleDisplayMode(.inline)
    }
}

/// Asks about keys of older builds, then opens the news when there are some.
struct Announcing: ViewModifier {
    @Environment(Store.self) private var store
    @Environment(Reading.self) private var reading
    @State private var asking: Provider?
    @AppStorage("news") private var known = -1
    @State private var open = false

    func body(content: Content) -> some View {
        content
            .task(id: First.shared.open) {
                // After the welcome, not over it.
                guard !First.shared.open else { return }
                // To someone who has just begun, everything is new.
                if known < 0, store.notebooks.isEmpty { known = News.updates.count }
                asking = unasked
                if asking == nil { await news() }
            }
            .alert("Send your notes to \(asking?.company ?? "")?", isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }), presenting: asking) { one in
                Button(one.yes) { answer(one, true) }
                Button("Not now", role: .cancel) { answer(one, false) }
            } message: { one in Text(one.terms) }
            .sheet(isPresented: $open, onDismiss: { known = News.updates.count; Tally.tell() }) {
                NavigationStack {
                    News(known: max(known, 0)).toolbar { Button("Done") { open = false } }
                }
            }
    }

    /// Whose key is here from before the app asked.
    private var unasked: Provider? { Provider.allCases.first { Key.kept($0) != nil && Key.allowed($0) == nil } }

    private func answer(_ one: Provider, _ yes: Bool) {
        Key.allow(one, yes)
        AppSign.follow()
        Task {
            // The first question has to be gone before the next can come.
            try? await Task.sleep(for: .seconds(0.6))
            asking = unasked
            guard asking == nil else { return }
            Task { await reading.read() }
            await news()
        }
    }

    private func news() async {
        guard !Phone.here, known < News.updates.count else { return }
        try? await Task.sleep(for: .seconds(0.8))
        open = true
    }
}
