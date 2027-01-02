import Foundation

/// A university whose Moodle lets apps in (each asked on 2027-01-01). Whoever studies at one that isn't here types its address.
struct School: Codable, Hashable, Identifiable {
    /// What it was chosen by. The address may turn out to be another one.
    let id: String
    var name: String
    var root: String
    /// Everybody signs in on the university's own page, although its Moodle would take a password too.
    var page: Bool?

    private init(_ name: String, _ root: String, _ land: String, also: String = "", page: Bool? = nil) {
        (self.name, self.root, self.page, self.land, self.also) = (name, "https://" + root, page, land, also)
        id = self.root
    }

    /// One that was typed. Its name comes from there.
    private init(typed root: String) { (id, name, self.root) = (root, "", root) }

    private var land = ""
    /// Other names that one may look for.
    private var also = ""
    private enum CodingKeys: CodingKey { case id, name, root, page }

    /// The one that the app began with.
    static let first = all[0]

    /// Those that fit what was typed, the user's own country first. An address is one too.
    static func found(_ text: String) -> [School] {
        let words = text.split(whereSeparator: \.isWhitespace), here = Locale.current.region?.identifier
        let fits = all.filter { one in words.allSatisfy { (one.name + " " + one.also + " " + one.root).localizedStandardContains($0) } }
        if fits.isEmpty, let root = Moodle.roots(text).first { return [School(typed: root)] }
        return fits.filter { $0.land == here } + fits.filter { $0.land != here }
    }

    var host: String { URL(string: root)?.host() ?? root }

    private static let all = [
        School("Ben-Gurion University", "moodle.bgu.ac.il/moodle", "IL", also: "BGU אוניברסיטת בן גוריון בנגב", page: true),
        School("Bar-Ilan University", "lemida.biu.ac.il", "IL", also: "BIU אוניברסיטת בר אילן"),
        School("TU Berlin", "isis.tu-berlin.de", "DE", also: "ISIS Technische Universität Berlin"),
        School("Humboldt University of Berlin", "moodle.hu-berlin.de", "DE", also: "HU Humboldt-Universität zu Berlin"),
        School("EPFL", "moodle.epfl.ch", "CH", also: "Lausanne"),
        School("University of Lausanne", "moodle.unil.ch", "CH", also: "UNIL Université de Lausanne"),
        School("University of Vienna", "moodle.univie.ac.at", "AT", also: "Universität Wien"),
        School("TU Wien", "tuwel.tuwien.ac.at", "AT", also: "TUWEL Technische Universität Vienna"),
        School("London School of Economics", "moodle.lse.ac.uk", "GB", also: "LSE"),
        School("University of Nottingham", "moodle.nottingham.ac.uk", "GB"),
        School("University of Warwick", "moodle.warwick.ac.uk", "GB"),
        School("Dublin City University", "loop.dcu.ie", "IE", also: "DCU Loop"),
        School("École Polytechnique", "moodle.polytechnique.fr", "FR", also: "Ecole"),
        School("Université PSL", "moodle.psl.eu", "FR", also: "Paris"),
        School("Université de Strasbourg", "moodle.unistra.fr", "FR"),
        School("Politecnico di Milano", "webeep.polimi.it", "IT", also: "WeBeep Milan Polimi"),
        School("Universitat Politècnica de Catalunya", "atenea.upc.edu", "ES", also: "UPC Atenea Barcelona"),
        School("University of Helsinki", "moodle.helsinki.fi", "FI", also: "Helsingin yliopisto"),
        School("Aalto University", "mycourses.aalto.fi", "FI", also: "MyCourses"),
        School("University of Tartu", "moodle.ut.ee", "EE", also: "Tartu Ülikool"),
        School("AGH University of Krakow", "upel.agh.edu.pl", "PL", also: "UPEL"),
    ]
}
