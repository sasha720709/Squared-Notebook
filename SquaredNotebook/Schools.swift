import Foundation

/// A university with a Moodle. Whoever studies at one that isn't here types its address.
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
        School("Technion", "moodle.technion.ac.il", "IL", also: "הטכניון"),
        School("Tel Aviv University", "moodle.tau.ac.il", "IL", also: "TAU אוניברסיטת תל אביב"),
        School("Hebrew University of Jerusalem", "moodle.huji.ac.il", "IL", also: "HUJI האוניברסיטה העברית בירושלים"),
        School("University of Haifa", "moodle.haifa.ac.il", "IL", also: "אוניברסיטת חיפה"),
        School("Bar-Ilan University", "lemida.biu.ac.il", "IL", also: "BIU אוניברסיטת בר אילן"),
        School("Reichman University", "moodle.runi.ac.il", "IL", also: "IDC אוניברסיטת רייכמן"),
        School("Technical University of Munich", "www.moodle.tum.de", "DE", also: "TUM Technische Universität München"),
        School("LMU Munich", "moodle.lmu.de", "DE", also: "Ludwig-Maximilians-Universität München"),
        School("RWTH Aachen", "moodle.rwth-aachen.de", "DE"),
        School("TU Berlin", "isis.tu-berlin.de", "DE", also: "ISIS Technische Universität Berlin"),
        School("Humboldt University of Berlin", "moodle.hu-berlin.de", "DE", also: "HU Humboldt-Universität zu Berlin"),
        School("Heidelberg University", "moodle.uni-heidelberg.de", "DE", also: "Universität Heidelberg"),
        School("Ruhr University Bochum", "moodle.ruhr-uni-bochum.de", "DE", also: "RUB Ruhr-Universität Bochum"),
        School("University of Duisburg-Essen", "moodle.uni-due.de", "DE", also: "Universität Duisburg-Essen"),
        School("TU Darmstadt", "moodle.tu-darmstadt.de", "DE", also: "Technische Universität Darmstadt"),
        School("TU Dortmund", "moodle.tu-dortmund.de", "DE", also: "Technische Universität Dortmund"),
        School("University of Potsdam", "moodle2.uni-potsdam.de", "DE", also: "Universität Potsdam"),
        School("ETH Zurich", "moodle-app2.let.ethz.ch", "CH", also: "ETHZ ETH Zürich"),
        School("EPFL", "moodle.epfl.ch", "CH", also: "Lausanne"),
        School("University of Lausanne", "moodle.unil.ch", "CH", also: "UNIL Université de Lausanne"),
        School("University of Geneva", "moodle.unige.ch", "CH", also: "UNIGE Université de Genève"),
        School("University of Vienna", "moodle.univie.ac.at", "AT", also: "Universität Wien"),
        School("TU Wien", "tuwel.tuwien.ac.at", "AT", also: "TUWEL Technische Universität Vienna"),
        School("University College London", "moodle.ucl.ac.uk", "GB", also: "UCL"),
        School("London School of Economics", "moodle.lse.ac.uk", "GB", also: "LSE"),
        School("University of Glasgow", "moodle.gla.ac.uk", "GB"),
        School("University of Bath", "moodle.bath.ac.uk", "GB"),
        School("University of Nottingham", "moodle.nottingham.ac.uk", "GB"),
        School("University of Warwick", "moodle.warwick.ac.uk", "GB"),
        School("Dublin City University", "loop.dcu.ie", "IE", also: "DCU Loop"),
        School("Maynooth University", "moodle.maynoothuniversity.ie", "IE"),
        School("École Polytechnique", "moodle.polytechnique.fr", "FR", also: "Ecole"),
        School("Université PSL", "moodle.psl.eu", "FR", also: "Paris"),
        School("Université Paris Cité", "moodle.u-paris.fr", "FR"),
        School("Université de Strasbourg", "moodle.unistra.fr", "FR"),
        School("Sorbonne Université", "moodle-sciences.sorbonne-universite.fr", "FR", also: "Paris"),
        School("Politecnico di Milano", "webeep.polimi.it", "IT", also: "WeBeep Milan Polimi"),
        School("University of Bologna", "virtuale.unibo.it", "IT", also: "Università di Bologna Virtuale"),
        School("Sapienza University of Rome", "elearning.uniroma1.it", "IT", also: "Sapienza Università di Roma"),
        School("University of Padua", "stem.elearning.unipd.it", "IT", also: "Università di Padova"),
        School("Universitat Politècnica de Catalunya", "atenea.upc.edu", "ES", also: "UPC Atenea Barcelona"),
        School("Universidad Politécnica de Madrid", "moodle.upm.es", "ES", also: "UPM"),
        School("Universidad Carlos III de Madrid", "aulaglobal.uc3m.es", "ES", also: "UC3M Aula Global"),
        School("University of Coimbra", "ucstudent.uc.pt", "PT", also: "Universidade de Coimbra"),
        School("University of Porto", "moodle2526.up.pt", "PT", also: "Universidade do Porto"),
        School("University of Helsinki", "moodle.helsinki.fi", "FI", also: "Helsingin yliopisto"),
        School("Aalto University", "mycourses.aalto.fi", "FI", also: "MyCourses"),
        School("University of Tartu", "moodle.ut.ee", "EE", also: "Tartu Ülikool"),
        School("Charles University", "dl1.cuni.cz", "CZ", also: "Univerzita Karlova Prague"),
        School("Eötvös Loránd University", "canvas.elte.hu", "HU", also: "ELTE"),
        School("Budapest University of Technology", "edu.vik.bme.hu", "HU", also: "BME"),
        School("AGH University of Krakow", "upel.agh.edu.pl", "PL", also: "UPEL"),
        School("University of Warsaw", "moodle.usos.uw.edu.pl", "PL", also: "Uniwersytet Warszawski"),
        School("Concordia University", "moodle.concordia.ca", "CA", also: "Montreal"),
        School("Université de Montréal", "studium.umontreal.ca", "CA", also: "StudiUM UdeM"),
        School("Université Laval", "sitescours.monportail.ulaval.ca", "CA"),
        School("North Carolina State University", "moodle-courses2527.wolfware.ncsu.edu", "US", also: "NC State"),
        School("UMass Amherst", "moodle.umass.edu", "US", also: "Massachusetts"),
        School("Louisiana State University", "moodle.lsu.edu", "US", also: "LSU"),
        School("Monash University", "learning.monash.edu", "AU"),
    ]
}
