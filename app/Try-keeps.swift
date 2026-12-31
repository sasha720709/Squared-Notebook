extension Gadget { func keeps() { Keeping.shared.begin([.icloud: icloud, .drive: drive]) } }
extension Guide { @MainActor static func begin(_ store: Store, _ icloud: ICloud) { begin(store) } }
