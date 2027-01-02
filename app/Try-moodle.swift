import CryptoKit
import PDFKit
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// A pretend Moodle: answers what the app asks, and notes who was asked with the sign-in.
final class Campus: URLProtocol {
    nonisolated(unsafe) static var token: String?
    nonisolated(unsafe) static var valid = true
    /// "moodle slides": how far the semester is.
    nonisolated(unsafe) static var week = 1
    nonisolated(unsafe) static var asked: [String] = []
    nonisolated(unsafe) static var strangers: [String] = []
    /// "moodle feedback": the homework at which the network is gone.
    nonisolated(unsafe) static var broken: Set<String> = []
    /// Homeworks that have got another grade since.
    nonisolated(unsafe) static var regraded: [String: String] = [:]
    static let jupyter = #####"""
{"nbformat": 4, "nbformat_minor": 5, "metadata": {}, "cells": [{"cell_type": "markdown", "metadata": {}, "source": ["# Assignment 4: Graphs\n", "\n", "**Due** in a week. See [the rules](https://example.org/rules).\n", "\n", "- Work in *pairs*\n", "- Use `numpy`\n", "\n", "1. First\n", "2. Second"]}, {"cell_type": "markdown", "metadata": {}, "source": ["## שאלה 1\n", "\n", "כתבו פונקציה שמחשבת את $\\sum_{i=1}^n i^2$ עבור `n` נתון.\n", "\n", "$$\\sum_{i=1}^{n} i^2=\\frac{n(n+1)(2n+1)}{6}$$\n", "\n", "| n | sum |\n", "|---|---|\n", "| 1 | 1 |\n", "| 2 | 5 |\n", "\n", "<div dir='rtl'>טקסט ב־div</div>"]}, {"cell_type": "code", "metadata": {}, "execution_count": 1, "source": ["import numpy as np\n", "# not a heading\n", "def squares(n):\n", "    \"\"\"<b>Return</b> the sum.\"\"\"\n", "    return sum(i ** 2 for i in range(n + 1))\n", "\n", "squares(4)"], "outputs": [{"output_type": "execute_result", "data": {"text/plain": ["30"]}, "metadata": {}, "execution_count": 1}]}, {"cell_type": "code", "metadata": {}, "execution_count": 1, "source": ["plot()"], "outputs": [{"output_type": "display_data", "data": {"image/png": "iVBORw0KGgoAAAANSUhEUgAAASwAAACgCAIAAAA5GsY1AAACIklEQVR4nO3OQQ0AIAADMfwHzyDjHmtSAT3vHiDUD2BcP4Bx/QDG9QMY1w9gXD+Acf0AxvUDGNcPYFw/gHH9AMb1AxjXD2BcP4Bx/QDG9QMY1w9gXD+Acf0AxvUDGNcPYFw/gHH9AMb1AxjXD2BcP4Bx/QDG9QMY1w9gXD+Acf0AxvUDGNcPYFw/gHH9AMb1AxjXD2BcP4Bx/QDG9QMY1w9gXD+Acf0AxvUDGNcPYFw/gHH9AMb1AxjXD2BcP4Bx/QDG9QMY1w9gXD+Acf0AxvUDGNcPYFw/gHH9AMb1AxjXD2BcP4Bx/QDG9QMY1w9gXD+Acf0AxvUDGNcPYFw/gHH9AMb1AxjXD2BcP4Bx/QDG9QMY1w9gXD+Acf0AxvUDGNcPYFw/gHH9AMb1AxjXD2BcP4Bx/QDG9QMY1w9gXD+Acf0AxvUDGNcPYFw/gHH9AMb1AxjXD2BcP4Bx/QDG9QMY1w9gXD+Acf0AxvUDGNcPYFw/gHH9AMb1AxjXD2BcP4Bx/QDG9QMY1w9gXD+Acf0AxvUDGNcPYFw/gHH9AMb1AxjXD2BcP4Bx/QDG9QMY1w9gXD+Acf0AxvUDGNcPYFw/gHH9AMb1AxjXD2BcP4Bx/QDG9QMY1w9gXD+Acf0AxvUDGNcPYFw/gHH9AMb1AxjXD2BcP4Bx/QDG9QMY1w9gXD+Acf0AxvUDGNcPYFw/gHH9AMb1AxjXD2BcP4Bx/QDGfa7nX3AKAROPAAAAAElFTkSuQmCC", "text/plain": ["<Figure>"]}, "metadata": {}}, {"output_type": "stream", "name": "stdout", "text": ["\u001b[31mred\u001b[0m\n", "done\n"]}]}, {"cell_type": "markdown", "metadata": {}, "source": ["### Picture\n", "![x](attachment:a.png)\n", "after it\n", "\n", "\\begin{align}a&=b\\\\c&=d\\end{align}"], "attachments": {"a.png": {"image/png": "iVBORw0KGgoAAAANSUhEUgAAAGQAAAA8CAIAAAAfXYiZAAAAsklEQVR4nO3OwQkAIAwAse6PO9sV/B0BIQNk7pnvUT+A9ANIP4D0A0g/gPQDSD+A9ANIP4D0A0g/gPQDSD+A9ANIP4D0A0g/gPQDSD+A9ANIP4D0A0g/gPQDSD+A9ANIP4D0A0g/gPQDSD+A9ANIP4D0A0g/gPQDSD+A9ANIP4D0A0g/gPQDSD+A9ANIP4D0A0g/gPQDSD+A9ANIP4D0A0g/gPQDSD+A9ANIP4D0A0g/gCxBzyvtNPSlogAAAABJRU5ErkJggg=="}}}, {"cell_type": "code", "metadata": {}, "execution_count": 1, "source": [], "outputs": []}, {"cell_type": "code", "metadata": {}, "execution_count": 1, "source": ["x0 = 0  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x1 = 1  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x2 = 2  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x3 = 3  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x4 = 4  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x5 = 5  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x6 = 6  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x7 = 7  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x8 = 8  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x9 = 9  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x10 = 10  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x11 = 11  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x12 = 12  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x13 = 13  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x14 = 14  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x15 = 15  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x16 = 16  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x17 = 17  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x18 = 18  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x19 = 19  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x20 = 20  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x21 = 21  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x22 = 22  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x23 = 23  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x24 = 24  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x25 = 25  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x26 = 26  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x27 = 27  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x28 = 28  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x29 = 29  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x30 = 30  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x31 = 31  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x32 = 32  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x33 = 33  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x34 = 34  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x35 = 35  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x36 = 36  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x37 = 37  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x38 = 38  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x39 = 39  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x40 = 40  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x41 = 41  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x42 = 42  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x43 = 43  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x44 = 44  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x45 = 45  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x46 = 46  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x47 = 47  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x48 = 48  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x49 = 49  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x50 = 50  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x51 = 51  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x52 = 52  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x53 = 53  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x54 = 54  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x55 = 55  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x56 = 56  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x57 = 57  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x58 = 58  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x59 = 59  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x60 = 60  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x61 = 61  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x62 = 62  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x63 = 63  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x64 = 64  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x65 = 65  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x66 = 66  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x67 = 67  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x68 = 68  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x69 = 69  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x70 = 70  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x71 = 71  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x72 = 72  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x73 = 73  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x74 = 74  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x75 = 75  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x76 = 76  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x77 = 77  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x78 = 78  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x79 = 79  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x80 = 80  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x81 = 81  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x82 = 82  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x83 = 83  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x84 = 84  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x85 = 85  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x86 = 86  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x87 = 87  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x88 = 88  # a long line of the code that goes on and on and on until it is really far too long for one line\n", "x89 = 89  # a long line of the code that goes on and on and on until it is really far too long for one line"], "outputs": []}, {"cell_type": "markdown", "metadata": {}, "source": ["Last words."]}]}
"""#####
    /// Two slides from PowerPoint: the first is green, the second red.
    static let deck = Data(base64Encoded: "UEsDBBQAAAAIACNOIV4vm14oigAAAPUAAAALAAAAX3JlbHMvLnJlbHONzz0OwjAMBeCrVDlAXRgYUJKJpSvqBaLU+RFNYiVGgtsTMRXEwOjnp8+yvOJmOJbcQqQ2PNKWmxKBmc4AzQZMpo2FMPeNKzUZ7mP1QMbejEc4TtMJ6t4QWu7NYV6VqPN6EMPyJPzHLs5Fi5di7wkz/zjx1eiyqR5ZCSIGqth6+G6PXRagJXx8qV9QSwMEFAAAAAgAI04hXhpKRm2pAAAALwEAABQAAABwcHQvcHJlc2VudGF0aW9uLnhtbI2OTQrCMBhErxK+A5i0thVD05WbgjtPEJLUBpofkgjV05takaIbdzM85jGtpz6oqGziSTuLZjPZSAODMSVPMY5iVIbHnfPKZja4YHjKNVyxGwYt1MmJm8lzXBLS4KCmlyeO2kd42/w/tu0LM602w7WFrvU0TrKX55g+GWnJoKwbQIEuMfSyAPyNDxtcLhj/qC4PJGYGx6KqCCGAxJ1BXVT7Opd1sD3WPQFQSwMEFAAAAAgAI04hXoHiUDSRAAAAbgEAAB8AAABwcHQvX3JlbHMvcHJlc2VudGF0aW9uLnhtbC5yZWxzvZC7CgIxEEV/JeQDdnZTWMhmK5ttxR8IyeSBeZFE0L83iMIKW1hZ3rlw5nDnM3rRXIrVulzJPfhYObWt5SNAlRaDqEPKGHujUwmi9VgMZCGvwiCwcTxA2TLoMm+ZZFWcllVNlFweGX9hJ62dxFOSt4Cx7byA6p3CDhTFYOP0Fd/Xaeg0CvsS7E8S7CMBX/MuT1BLAwQUAAAACAAjTiFeLnw8im4BAADIAwAAFQAAAHBwdC9zbGlkZXMvc2xpZGUxLnhtbK1T207DMAz9lSgfQLJu2kZF9wADXhCqNH4ga9MuUm5yQtfx9SRpy8YD0iTWB9uxj4/s0+TB5k7WqFdSu5wV+OC9zQlx1YEr5u6M5TrUGgOK+XCEltTAjkK3SpKM0iVRTGg89sM1/aZpRMW3pvpUXPuBBLhkXhjtDsK6ic1ew2aBu0CTun+NtHmwebWTdfTOfgDnQxSt7na2hIR470pAoi5whpFmihd4j8lYiSAy4FNALjtd8izvG1DRh7VQX2CK0SlaEnO896gKyfvZYkFpKFWhNlvR+EUEObdbcP6VG4ViUGDglccxz7o35wfoBIlpZ6SoX4SU6QDt/kkC6pgMezyvtvNsZL+AkWlkm/v+0dSn2LkPPq0W2KNJG0FQRDLdFpiHP+u+wshrOm7kE+1gYZgqUU+UZJL4b6HntxF6VDGqnWU/ip41X02ApPn6BpprE5Uk/5NySc9SlubIoTRCezS7SlZyvspkut0kPeDNN1BLAwQUAAAACAAjTiFexfKm5G4BAADIAwAAFQAAAHBwdC9zbGlkZXMvc2xpZGUyLnhtbK1T207DMAz9lSgfQLIybaWie2AIXhCqNH4ga9MuUm5yQtfx9SRpy8YD0iTWB9uxj4/s0+TRFk42aFBSu4KV+OC9LQhx9YEr5u6M5TrUWgOK+XCEjjTAjkJ3SpKM0hVRTGg89cM1/aZtRc2fTf2puPYjCXDJvDDaHYR1M5u9hs0Cd4Emdf8aafNoi3onm+id/QDOxyha3e9sBQnx3leARFPiDCPNFC/xHpOpEkFkxKeAXHa65FkxtKCiD2uhocQUo1O0JOb44FEdkg+L5ZLSUKpDbbGm8YsIcm634PwrNwrFoMTAa49jnvVvzo/QGRLTzkjRvAgp0wG6/VYC6pks8XaV5Vk+sV/AyDyyLfzwZJpT7NwHn1YL7NGkjSAoIpnuSszDn3VfYeScThv5RDtaGKdK1DMlmSX+W+j72wg9qRjVzrIfRc+ar2dA0jy/gebaRCXJ/6Rc0bOUlTlyqIzQHmVXyUrOV5nMt5ukB7z5BlBLAQIUAxQAAAAIACNOIV4vm14oigAAAPUAAAALAAAAAAAAAAAAAACAAQAAAABfcmVscy8ucmVsc1BLAQIUAxQAAAAIACNOIV4aSkZtqQAAAC8BAAAUAAAAAAAAAAAAAACAAbMAAABwcHQvcHJlc2VudGF0aW9uLnhtbFBLAQIUAxQAAAAIACNOIV6B4lA0kQAAAG4BAAAfAAAAAAAAAAAAAACAAY4BAABwcHQvX3JlbHMvcHJlc2VudGF0aW9uLnhtbC5yZWxzUEsBAhQDFAAAAAgAI04hXi58PIpuAQAAyAMAABUAAAAAAAAAAAAAAIABXAIAAHBwdC9zbGlkZXMvc2xpZGUxLnhtbFBLAQIUAxQAAAAIACNOIV7F8qbkbgEAAMgDAAAVAAAAAAAAAAAAAACAAf0DAABwcHQvc2xpZGVzL3NsaWRlMi54bWxQSwUGAAAAAAUABQBOAQAAngUAAAAA")!
    static let root = "https://moodle.bgu.ac.il/moodle"
    /// Somebody in the third year: many courses, and what lecturers write comes with all of its formatting.
    static let heavy = CommandLine.arguments.contains("heavy")
    /// The homework is shown as after "Show all". try/ways.py puts this into the app's code.
    nonisolated(unsafe) static var whole = false
    static let words = String(repeating: "<p dir=\"rtl\" style=\"text-align: right;\"><span style=\"font-size: 0.9375rem;\">יש להגיש את העבודה בזוגות עד יום חמישי &nbsp;(<strong>לא יתקבלו הגשות באיחור</strong>). See the <a href=\"https://moodle.bgu.ac.il/moodle/mod/page/view.php?id=1\">rules</a>.</span></p>\r\n", count: 10)

    override class func canInit(with request: URLRequest) -> Bool { CommandLine.arguments.contains("moodle") }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    static func pdf(_ words: String, _ pages: Int) -> Data {
        UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842)).pdfData { context in
            for page in 1...pages {
                context.beginPage()
                ("\(words), page \(page)" as NSString).draw(at: CGPoint(x: 60, y: 60), withAttributes: [.font: UIFont.systemFont(ofSize: 22)])
            }
        }
    }

    private static func file(_ name: String, host: String = "moodle.bgu.ac.il") -> [String: Any] {
        ["type": "file", "filename": name, "fileurl": "https://\(host)/moodle/webservice/pluginfile.php/1/\(name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)!)?forcedownload=1", "filesize": 34_000]
    }

    private static func crowd(_ start: Double) -> [[String: Any]] {
        var all: [[String: Any]] = []
        for id in 1...30 { all.append(["id": id, "fullname": "Course \(id)", "startdate": start, "enddate": 0]) }
        return all
    }

    private static func pile(_ now: Double) -> [String: Any] {
        var courses: [[String: Any]] = []
        for course in 1...30 {
            var tasks: [[String: Any]] = []
            let due = now + (course < 6 ? 2.0 : -20.0) * 86_400
            for one in 1...8 {
                let sheet = file("hw\(one).pdf")
                tasks.append(["id": course * 100 + one, "cmid": course * 1000 + one, "course": course, "name": "Homework \(one)", "duedate": due, "timemodified": now, "intro": words, "introattachments": [sheet]])
            }
            courses.append(["id": course, "assignments": tasks])
        }
        return ["courses": courses]
    }

    /// A PDF with two notes that somebody has typed into it.
    static let noted: Data = {
        let paper = PDFDocument(data: pdf("Homework 3", 2))!
        for (page, words, y) in [(0, "Units are missing", 500.0), (1, "חסר מקרה בסיס", 300)] {
            let note = PDFAnnotation(bounds: CGRect(x: 300, y: y, width: 20, height: 20), forType: .text, withProperties: nil)
            note.contents = words
            paper.page(at: page)!.addAnnotation(note)
        }
        return paper.dataRepresentation()!
    }()

    /// "moodle feedback": what was handed in, and what the teacher said about it.
    private static func checked(_ what: String, _ fields: [String: String], _ now: Double) -> Any? {
        let day = 86_400.0
        if what == "mod_assign_get_assignments" {
            return ["courses": [["id": 1, "assignments": [(31, "Homework 4", -6.0), (32, "Homework 3", -9), (33, "Homework 2", -12), (34, "Homework 5", 3), (35, "Homework 1", -65), (36, "Homework 4b", -2), (37, "Homework 2b", -13), (38, "Homework 1b", -14), (39, "מטלה 5", -3), (40, "מטלה 6", -2), (42, "Homework 7", -4), (43, "Homework 8", -5), (44, "Homework 9", -5), (45, "Homework 10", -4)].map { ["id": $0.0, "cmid": $0.0 + 100, "course": 1, "name": $0.1, "duedate": now + $0.2 * day, "timemodified": now - 70 * day, "intro": ""] as [String: Any] }]]]
        }
        guard what == "mod_assign_get_submission_status" else { return nil }
        func said(_ grade: String, _ ago: Double, _ words: String, _ files: [[String: Any]] = [], handed: [[String: Any]] = []) -> [String: Any] {
            ["lastattempt": ["submission": ["status": "submitted", "plugins": [["type": "file", "name": "x", "fileareas": [["area": "submission_files", "files": handed]]], ["type": "comments", "name": "y"]]]],
             "feedback": ["grade": ["grade": "1"], "gradefordisplay": grade, "gradeddate": now - ago * day,
                          "plugins": [["type": "comments", "name": "c", "fileareas": [], "editorfields": [["name": "comments", "description": "", "text": words, "format": 1]]], ["type": "file", "name": "f", "fileareas": [["area": "feedback_files", "files": files]]]]], "warnings": []] as [String: Any]
        }
        switch fields["assignid"] {
        case "31": return said("87.00&nbsp;/&nbsp;100.00", 1, "<p>Good work, but explain your steps more.</p><p>Question 2: wrong case of the Master theorem,<br>there is no log factor here.</p><p>Question 3: the base case is missing.</p>")
        case "32": return said("8.50 / 10.00", 2, "", [file("checked.pdf")], handed: [file("mine.pdf")])
        case "33": return said("100.00 / 100.00", 3, "")
        case "37": return said("95.00 / 100.00", 4, "", handed: [file("mine.pdf")])
        // At Ben-Gurion, a teacher may give a word. And Moodle makes a copy by itself, also when nothing was written into it.
        case "39": return said(regraded["39"] ?? "הוגש", regraded["39"] == nil ? 5 : 0, "", [file("same.pdf")], handed: [file("mine.pdf")])
        case "40": return said("לא הוגש", 5, "", [file("same.pdf")])
        case "35", "42", "45":
            // The teacher drew on it in Moodle: then there are also copies that Moodle only works with. Nothing was drawn on 42,
            // and with 45 the drawings are on what was handed in the time before.
            func drawn(_ files: [[String: Any]]) -> [String: Any] { ["type": "editpdf", "name": "Annotate PDF", "fileareas": [["area": "download", "files": files], ["area": "combined", "files": [file("combined.pdf")]], ["area": "partial", "files": []], ["area": "stamps", "files": [file("smile.png")]]]] }
            var all = said(fields["assignid"] == "42" ? "100.00 / 100.00" : fields["assignid"] == "35" ? "95.50 / 100.00" : "95.00 / 100.00", fields["assignid"] == "35" ? 60 : 5, "", handed: [file("mine.pdf")]), answer = all["feedback"] as! [String: Any]
            // 35 was handed in once, long ago.
            answer["plugins"] = [drawn(fields["assignid"] == "35" ? [file("red.pdf")] : [])]
            all["feedback"] = answer
            if fields["assignid"] == "45" { all["previousattempts"] = [["attemptnumber": 0, "submission": ["plugins": [["type": "file", "name": "x", "fileareas": [["area": "submission_files", "files": [file("mine.pdf")]]]]]], "grade": ["grade": "50"], "feedbackplugins": [drawn([file("red.pdf")])]]] }
            return all
        case "43": return said("80.00 / 100.00", 5, "", [file("red.pdf")], handed: [file("mine.pdf")])
        case "44": return said("60.00 / 100.00", 5, "", [file("gone.pdf")], handed: [file("mine.pdf")])
        case "38": return ["exception": "x", "errorcode": "nopermissions", "message": "No grades here"]
        default: return ["lastattempt": ["submission": ["status": "new", "plugins": []]], "warnings": []] as [String: Any]
        }
    }

    private static func answer(_ what: String, _ fields: [String: String]) -> Any {
        let now = Date.now.timeIntervalSince1970.rounded(), day = 86_400.0
        if CommandLine.arguments.contains("feedback"), let said = checked(what, fields, now) { return said }
        if CommandLine.arguments.contains("glide") {
            let names = ["מבני נתונים להנדסת תוכנה ומערכות מידע מתקדמות סמ 1", "בסיסי נתונים 202-1-9999 סמסטר א' תשפ״ז", "מבוא לבינה מלאכותית (קבוצה 2)", "Introduction to Probability and Statistics for Engineers 2 / הסתברות למהנדסים 2"]
            let tasks = ["מטלה 3", "מטלה 4", "עבודת בית 2 - רשתות נוירונים, רגרסיה לוגיסטית והערכת מודלים על נתונים אמיתיים", "Homework 5"]
            if what == "core_enrol_get_users_courses" { return names.enumerated().map { ["id": $0 + 1, "fullname": $1, "startdate": now - 60 * day, "enddate": 0] } }
            if what == "mod_assign_get_assignments" { return ["courses": tasks.enumerated().map { ["id": $0 + 1, "assignments": [["id": $0 + 1, "cmid": $0 + 101, "course": $0 + 1, "name": $1, "duedate": now + Double($0 + 1) * day, "timemodified": now, "intro": "", "introattachments": []]]] as [String: Any] }] }
        }
        if heavy, what == "core_enrol_get_users_courses" { return crowd(now - 60 * day) }
        if heavy, what == "mod_assign_get_assignments" { return pile(now) }
        func task(_ id: Int, _ course: Int, _ name: String, due: Double, from: Double = 0, changed: Double = 0, words: String = "", _ files: [[String: Any]] = []) -> [String: Any] {
            ["id": id, "cmid": id + 100, "course": course, "name": name, "duedate": due, "allowsubmissionsfromdate": from, "timemodified": changed, "intro": words, "introattachments": files]
        }
        switch what {
        case "core_webservice_get_site_info": return ["userid": 7, "fullname": "Dana Levi"]
        case "core_enrol_get_users_courses":
            return [["id": 1, "fullname": "אלגוריתמים / Algorithms", "displayname": "אלגוריתמים / Algorithms", "startdate": now - 60 * day, "enddate": 0],
                    ["id": 2, "fullname": "Databases &amp; Queries", "startdate": now - 60 * day, "enddate": now + 40 * day],
                    ["id": 3, "fullname": "Old course", "startdate": now - 500 * day, "enddate": now - 300 * day]]
        case "mod_assign_get_assignments":
            guard fields["courseids[0]"] == "1", fields["courseids[2]"] == "3" else { return ["exception": "x", "errorcode": "invalidparameter", "message": "courses missing"] }
            return ["warnings": [], "courses": [
                ["id": 1, "assignments": [
                    task(11, 1, "Homework 5", due: now + 2 * day, [file("hw5.pdf"), file("graph.png"), file("starter.zip"), file("spy.pdf", host: "elsewhere.example")]),
                    task(12, 1, "Homework 4", due: now - 2 * day, [file("hw4.pdf")]),
                    task(13, 1, "Homework 6", due: now + 9 * day),
                    task(14, 1, "Handed in", due: now + 1 * day)]],
                ["id": 2, "assignments": [
                    task(21, 2, "תרגיל 3", due: now + 5 * day, words: "<p>כתבו שאילתה &lt;SQL&gt;<br>בזוגות.</p><style>p{}</style>"),
                    task(22, 2, "Without a date", due: 0, changed: now - 3 * day, words: "<p>Read.</p>"),
                    task(23, 2, "Without a date, old", due: 0, changed: now - 90 * day),
                    task(24, 2, "Broken", due: now + 20 * day, [file("gone.pdf")]),
                    task(26, 2, "Jupyter", due: now + 21 * day, [file("assignment_4.ipynb")]),
                    task(27, 2, "One missing", due: now + 22 * day, [file("gone.pdf"), file("hw7.pdf")]),
                    task(28, 2, "Not really Jupyter", due: now + 23 * day, [file("odd.ipynb")]),
                    task(25, 2, "Not yet", due: now + 20 * day, from: now + 10 * day)]],
                ["id": 3, "assignments": []]]]
        case "mod_assign_get_submission_status": return ["lastattempt": fields["assignid"] == "14" ? ["submission": ["status": "submitted"]] : ["submission": ["status": "new"]], "warnings": []] as [String: Any]
        case "core_course_get_contents":
            if heavy {
                var weeks: [[String: Any]] = []
                for week in 1...14 {
                    var all: [[String: Any]] = []
                    for one in 1...8 {
                        var sheet = file("lecture\(week)_\(one).pdf")
                        sheet["timemodified"] = now - Double(one) * day
                        all.append(["id": week * 100 + one, "name": "Lecture \(week).\(one)", "modname": "resource", "description": words, "contents": [sheet]])
                    }
                    weeks.append(["id": week, "name": "Week \(week)", "summary": words, "modules": all])
                }
                return weeks
            }
            if CommandLine.arguments.contains("slides") {
                // What the lecturer puts there from week to week.
                func sheet(_ id: Int, _ name: String, _ files: [(String, Double)], kind: String = "resource", again: Int = 1) -> [String: Any] {
                    ["id": id, "name": name, "modname": kind, "contents": files.map { one in
                        var all = file(one.0)
                        all["timemodified"] = now - one.1 * day
                        all["fileurl"] = (all["fileurl"] as! String).replacingOccurrences(of: "/1/", with: "/\(id)/\(again)/")
                        return all
                    }]
                }
                guard fields["courseid"] == "1" else {
                    guard week > 1, fields["courseid"] == "2" else { return [] }
                    var all = [sheet(620, "הרצאה 4 - נרמול סכמות", [("lecture norm.pdf", 0)])]
                    if week > 4 {
                        // A lot at once: also PowerPoint, one that can't be read, and a large one.
                        for (id, name) in [(621, "lecture a.pdf"), (622, "lecture bb.pdf"), (623, "deck one.pptx"), (624, "lecture ccc.pdf"), (625, "broken.pptx"), (626, "deck two.pptx")] { all.append(sheet(id, "Week 5, part \(id - 620)", [(name, 0)])) }
                        var large = sheet(627, "Week 5, part 7", [("lecture large.pdf", 0)]), files = large["contents"] as! [[String: Any]]
                        files[0]["filesize"] = 90_000_000
                        large["contents"] = files
                        all.append(large)
                    }
                    return [["id": 9, "name": "מצגות", "modules": all]]
                }
                var all = [sheet(601, "Lecture 1", [("lecture1.pdf", 30)]), sheet(603, "Exercise sheet", [("ex2.pdf", 1)]), sheet(604, "Syllabus", [("syllabus.pdf", 1)])]
                if week < 3 { all.append(sheet(602, "Lecture 2", [("lecture2.pdf", 1)])) }
                if week > 1 { all += [sheet(605, "Lecture 3: Shortest paths", [("lecture3.pdf", 0)], again: week), sheet(606, "Recitations", [("rec_4.pdf", 0), ("rec_4_solutions.pdf", 0)], kind: "folder")] }
                if week > 3 { all.append(sheet(607, "Chapter 5", [("lecture5.pdf", 0)])) }
                return [["id": 1, "name": "Week \(week)", "modules": all]]
            }
            guard fields["courseid"] == "1" else { return [] }
            return [["id": 1, "name": "General", "modules": [["id": 501, "name": "Syllabus", "modname": "resource", "contents": [file("syllabus.pdf")]], ["id": 502, "name": "Zoom", "modname": "url", "contents": [["type": "url", "filename": "x", "fileurl": "https://zoom.us/1"]]]]],
                    ["id": 2, "name": "Homework", "modules": [["id": 113, "name": "Homework 6", "modname": "assign"], ["id": 503, "name": "Sheet 6", "modname": "resource", "contents": [file("sheet.pdf")]], ["id": 504, "name": "Sheet 7", "modname": "resource", "contents": [file("sheet7.pdf")]]]]]
        default: return ["exception": "x", "errorcode": "nofunction", "message": "There is no \(what)"]
        }
    }

    override func startLoading() {
        let url = request.url!, host = url.host() ?? ""
        var body = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var some = [UInt8](repeating: 0, count: 4096)
            while case let count = stream.read(&some, maxLength: 4096), count > 0 { body.append(contentsOf: some.prefix(count)) }
        }
        let text = String(decoding: body, as: UTF8.self), secret = "secret+/token"
        if text.contains("submission_status"), Self.broken.contains(where: { text.contains("assignid=\($0)&") || text.hasSuffix("assignid=\($0)") }) {
            client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost))
            return
        }
        if host != "moodle.bgu.ac.il", url.absoluteString.contains("secret") || text.contains("secret") { Self.strangers.append(host) }
        var parts = URLComponents()
        parts.percentEncodedQuery = text.isEmpty || text.hasPrefix("[") ? url.query(percentEncoded: true) : text
        let fields = Dictionary((parts.queryItems ?? []).map { ($0.name, $0.value ?? "") }) { $1 }
        var data = Data(), type = "application/json"
        func json(_ value: Any) { data = try! JSONSerialization.data(withJSONObject: value) }
        var code = 200
        if url.path().hasSuffix("service-nologin.php") {
            // Other universities: each signs in another way.
            Self.asked.append(url.absoluteString)
            let root = url.absoluteString.components(separatedBy: "/lib/ajax/")[0]
            func site(_ kind: Int, _ ways: [String], form: Int = 1, lets: Int = 1, root: String = root) { json([["error": false, "data": ["wwwroot": root, "sitename": "The Moodle &amp; Co", "enablemobilewebservice": lets, "typeoflogin": kind, "launchurl": root + "/admin/tool/mobile/launch.php", "showloginform": form, "identityproviders": ways.map { ["name": "Way", "url": $0, "iconurl": ""] }]]]) }
            switch root {
            case "https://page.example": site(2, [])
            case "https://under.example/moodle": site(3, [])
            case "https://word.example": site(1, [])
            case "https://both.example": site(1, [root + "/auth/oauth2/login.php?id=4&wantsurl=%2F&sesskey=x", root + "/login/index.php?authCAS=CAS"])
            case "https://moved.example": site(2, [], root: "https://www.moved.example")
            case "https://closed.example": site(2, [], lets: 0)
            case "https://plain.example": site(2, [], root: "http://plain.example")
            default: (data, code, type) = (Data("<html>404</html>".utf8), 404, "text/html")
            }
        } else if url.path().hasSuffix("/login/token.php") {
            Self.asked.append(url.absoluteString)
            json(fields["username"] == "dana+1" && fields["password"] == "p&w=1 +ü" && fields["service"] == "moodle_mobile_app" ? ["token": "abc"] : ["error": "Invalid login", "errorcode": "invalidlogin"])
        } else if url.path().hasSuffix("server.php") {
            Self.asked.append(fields["wsfunction"] ?? "?")
            json(Self.valid && fields["wstoken"] == secret ? Self.answer(fields["wsfunction"] ?? "", fields) : ["exception": "x", "errorcode": "invalidtoken", "message": "Invalid token"])
        } else if url.path().contains("pluginfile") {
            let name = url.lastPathComponent
            Self.asked.append(name)
            if fields["token"] != secret || name == "gone.pdf" { json(["error": "No file", "errorcode": "filenotfound"]) } else if name == "checked.pdf" { (data, type) = (Self.noted, "application/pdf") } else if name.hasPrefix("deck") { (data, type) = (Self.deck, "application/zip") } else if name.hasPrefix("lecture") {
                // Slides lie on their side.
                let page = CGRect(x: 0, y: 0, width: 720, height: 405)
                (data, type) = (UIGraphicsPDFRenderer(bounds: page).pdfData { context in
                    for number in 1...3 {
                        context.beginPage()
                        UIColor(hue: Double(name.count % 7) / 7, saturation: 0.5, brightness: 0.8, alpha: 1).setFill()
                        context.fill(CGRect(x: 0, y: 0, width: 720, height: 120))
                        ("\(name) \(number)" as NSString).draw(at: CGPoint(x: 50, y: 170), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 60)])
                    }
                }, "application/pdf")
            } else if name == "same.pdf" { (data, type) = (Self.pdf("mine.pdf", 2), "application/pdf") } else if name == "red.pdf" {
                // The same again, with a red circle on the second page.
                (data, type) = (UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842)).pdfData { context in
                    for page in 1...2 {
                        context.beginPage()
                        ("mine.pdf, page \(page)" as NSString).draw(at: CGPoint(x: 60, y: 60), withAttributes: [.font: UIFont.systemFont(ofSize: 22)])
                        if page == 2 { UIColor.red.setStroke(); UIBezierPath(ovalIn: CGRect(x: 50, y: 50, width: 90, height: 40)).stroke() }
                    }
                }, "application/pdf")
            } else if name.hasSuffix("pdf") { (data, type) = (Self.pdf(name, name == "hw5.pdf" ? 3 : name == "mine.pdf" ? 2 : 1), "application/pdf") } else if name.hasSuffix("ipynb") { data = Data((name == "odd.ipynb" ? "{\"a\": 1}" : Self.jupyter).utf8) } else if name.hasSuffix("png") {
                (data, type) = (UIGraphicsImageRenderer(size: CGSize(width: 300, height: 200)).pngData { UIColor.orange.setFill(); $0.fill(CGRect(x: 0, y: 0, width: 300, height: 200)) }, "image/png")
            } else { (data, type) = (Data("zip".utf8), "application/zip") }
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: code, httpVersion: nil, headerFields: ["Content-Type": type])!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
}

enum Lifts { static let here = CommandLine.arguments.contains("lifted") || !["glide", "menu", "back", "upward"].contains(where: CommandLine.arguments.contains) }

extension View {
    /// Can be dragged, but not where swipes are tried: see try/ways.py.
    @ViewBuilder func lifted(_ id: @autoclosure @escaping () -> String) -> some View { if Lifts.here { draggable(id()) } else { self } }
    @ViewBuilder func lifted(_ thing: @escaping () -> NSItemProvider) -> some View { if Lifts.here { onDrag(thing) } else { self } }
}

/// "often": what happened lately around the swipes, with the time. Only the newest are kept.
@MainActor var lately: [String] = []
@MainActor func told(_ text: String) {
    lately.append(String(format: "%.0f ", CACurrentMediaTime() * 1000) + text)
    if lately.count > 200 { lately.removeFirst() }
}

/// A pan that tells what becomes of it, and who did that.
final class ToldPan: UIPanGestureRecognizer {
    private var number: String { "pan \(ObjectIdentifier(self).hashValue % 1000)" }
    private func who() -> String { Thread.callStackSymbols.dropFirst(2).prefix(14).map { $0.split(separator: " ").dropFirst(3).prefix(1).joined() }.joined(separator: " < ") }
    override var state: UIGestureRecognizer.State { didSet { if state != oldValue { told("\(number) state \(oldValue.rawValue) to \(state.rawValue)" + (state == .failed || state == .cancelled ? " by " + who() : "")) } } }
    override var isEnabled: Bool { didSet { told("\(number) enabled \(isEnabled) by " + who()) } }
    override func reset() {
        super.reset()
        told("\(number) reset, on \(view.map { "\(type(of: $0))" } ?? "no view") by " + who())
    }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) { told("\(number) finger down"); super.touchesBegan(touches, with: event) }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) { if state == .possible { told("\(number) finger moved to \(Int(touches.first?.location(in: nil).x ?? 0))") }; super.touchesMoved(touches, with: event) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { told("\(number) finger cancelled by " + who()); super.touchesCancelled(touches, with: event) }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { told("\(number) finger up"); super.touchesEnded(touches, with: event) }
    deinit { MainActor.assumeIsolated { told("a pan is gone") } }
}

/// How long nothing else could happen, such as a line of the pen.
@MainActor final class Still: NSObject {
    private(set) var gaps: [Double] = []
    private var last = 0.0, link: CADisplayLink?
    func start() { link = CADisplayLink(target: self, selector: #selector(step)); link?.add(to: .main, forMode: .common) }
    func stop() { link?.invalidate() }
    @objc private func step(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        if last > 0 { gaps.append((now - last) * 1000) }
        last = now
    }
    var longest: String { gaps.sorted(by: >).prefix(8).map { String(format: "%.0f", $0) }.joined(separator: ", ") }
}

extension Try {
    /// "moodle heavy": does the app stand still while it looks?
    private func heavily() async {
        Campus.token = "secret+/token"
        let moodle = Moodle.shared
        moodle.pretend()
        let one = ContinuousClock().measure { for _ in 1...20 { _ = Moodle.plain(Campus.words) } }
        say("plain: \(Campus.words.utf8.count) bytes take \(one / 20)")
        for turn in 1...4 {
            let still = Still(), from = CACurrentMediaTime()
            still.start()
            await wait(0.3)
            await moodle.look(now: true)
            let took = CACurrentMediaTime() - from - 0.3
            await wait(0.3)
            still.stop()
            say("HEAVY \(turn): \(moodle.open.count) open, trouble \(moodle.trouble ?? "none"), \(Int(took * 1000)) ms in all, longest stops \(still.longest) ms")
        }
        say("moodle heavy: \(wrong) things wrong")
    }

    /// "moodle feedback key": the grade at the homework, and the teacher's words as comments where they belong. None gets lost, and none is made up.
    private func feeding(_ cloud: Cloud, _ shot: (String, AnyView, CGSize, String, Bool) async -> Void) async {
        for (whole, grade, perfect) in [("87.00 / 100.00", "87", false), ("87,50 / 100,00", "87.5", false), ("100.00 / 100.00", "100", true), ("8.50 / 10.00", "8.5/10", false), ("10 / 10", "10/10", true), ("90 %", "90", false), ("Passed", "Passed", false), ("-", "", false), ("", "", false)] {
            let short = Moodle.short(whole)
            check(short.grade == grade && short.perfect == perfect, "“\(whole)” is “\(short.grade)”, \(short.perfect)")
        }
        let moodle = Moodle.shared, stage = Stage()
        Stage.now = stage
        Key.allow(.claude, true)
        say("FEEDBACK the AI is \(Job.answers.model.id), ready \(Job.answers.ready), here \(Job.answers.local)")
        moodle.signOut()
        Campus.token = "secret+/token"
        moodle.pretend()
        for one in store.notebooks { store.delete(.notebook(one.id)) }
        for one in store.folders(in: nil) { store.delete(.folder(one.id)) }
        let algorithms = store.addFolder("Algorithms", in: nil), book = make(2, down: false)
        store.update(book) { ($0.name, $0.folder) = ("Homework 4", algorithms.id) }
        moodle.kept.made[31] = book
        Campus.broken = ["36"]
        await moodle.look(now: true)
        let asked = moodle.kept.asked ?? [:]
        check(asked[36] == nil && asked[31] != nil && asked[38] != nil, "asked: \(asked.keys.sorted())")
        check(moodle.checked(moodle.homework(38)!) == nil && moodle.trouble == nil, "Moodle's no about one of them is taken for something")
        // Only twelve are asked about at a time.
        await moodle.look(now: true)
        Campus.broken = []
        say("FEEDBACK row \(moodle.row.map(\.name)), grades \(moodle.row.map { moodle.checked($0)?.grade ?? "-" }), trouble \(moodle.trouble ?? "none")")
        check(Set(moodle.back.new.map(\.id)) == [31, 32, 33, 37, 39, 40, 42, 43, 44, 45] && moodle.row.first?.id == 34 && moodle.row.count == 11, "not the right ones in the row")
        check(moodle.checked(moodle.homework(31)!)?.words == "Good work, but explain your steps more.\nQuestion 2: wrong case of the Master theorem,\nthere is no log factor here.\nQuestion 3: the base case is missing.", "the words are wrong: \(moodle.checked(moodle.homework(31)!)?.words ?? "none")")
        check(moodle.older.map(\.id) == [35] && moodle.checked(moodle.homework(35)!)?.grade == "95.5" && moodle.checked(moodle.homework(35)!)?.back.map(\.name) == ["red.pdf"], "the old one isn't known, or not its marked copy: \(moodle.older.map(\.name)), \(String(describing: moodle.checked(moodle.homework(35)!)))")
        await shot("the grades", AnyView(NavigationStack { FolderView(id: nil, path: .constant([])) }), CGSize(width: 840, height: 800), "en", false)
        await shot("the grades, in Hebrew and dark", AnyView(NavigationStack { FolderView(id: nil, path: .constant([])) }), CGSize(width: 840, height: 800), "he", true)
        // What was checked long ago is there when everything is shown, and it is no news. It stays when there is nothing to do.
        check(moodle.isNew(moodle.homework(31)!) && !moodle.isNew(moodle.homework(35)!), "the old one is news, or the new one isn't")
        let before = moodle.kept
        Campus.whole = true
        await shot("all of them, and one of long ago", AnyView(NavigationStack { FolderView(id: nil, path: .constant([])) }), CGSize(width: 840, height: 900), "en", false)
        moodle.kept.hidden.formUnion(moodle.row.map(\.id))
        moodle.kept.lectures = []
        check(moodle.row.isEmpty && moodle.older.map(\.id) == [35], "left are \(moodle.row.map(\.id)) and \(moodle.older.map(\.id))")
        await shot("only that of long ago", AnyView(NavigationStack { FolderView(id: nil, path: .constant([])) }), CGSize(width: 840, height: 600), "en", false)
        Campus.whole = false
        await shot("only that of long ago, not everything shown", AnyView(NavigationStack { FolderView(id: nil, path: .constant([])) }), CGSize(width: 840, height: 600), "en", false)
        moodle.kept = before
        // Words in place of a grade, and copies with nothing in them.
        for (whole, missed, fine) in [("לא הוגש", true, false), ("הוגש", false, true), ("Not submitted", true, false), ("Submitted", false, true), ("Passed", false, true), ("Not passed", false, false), ("נכשל", false, false), ("לא עבר", false, false), ("Не сдано", true, false), ("Зачёт", false, true), ("Зачтено", false, true), ("Не зачтено", false, false), ("Незачтено", false, false), ("87 / 100", false, false), ("100 / 100", false, true), ("", false, false)] {
            let short = Moodle.short(whole), one = Moodle.Checked(grade: short.grade, whole: whole, perfect: short.perfect, words: "", back: [], handed: [], when: .now, came: .now)
            check(one.missed == missed && one.fine == fine, "“\(whole)” is \(one.missed ? "" : "not ")missed, \(one.fine ? "" : "not ")fine")
        }
        func card(_ id: Int, _ problem: String? = nil) -> AnyView {
            AnyView(HomeworkCard(homework: moodle.homework(id)!, working: false, finding: false, problem: .constant(problem), look: {}, bring: {}, hide: {}).background(Color(.systemBackground)).frame(maxHeight: .infinity, alignment: .top))
        }
        for id in [34, 31, 35, 39, 40, 42, 43, 44, 45] { await shot("window \(id)", card(id), CGSize(width: 300, height: 420), id == 39 ? "he" : "en", id == 40) }
        for (id, clean) in [(39, true), (40, nil), (42, nil), (43, false), (35, false), (45, false), (44, nil)] as [(Int, Bool?)] { check(moodle.checked(moodle.homework(id)!)?.clean == clean, "\(id) is taken for \(String(describing: moodle.checked(moodle.homework(id)!)?.clean))") }
        check([39, 40, 42].allSatisfy { moodle.checked(moodle.homework($0)!)?.says == false } && [35, 43, 44, 45].allSatisfy { moodle.checked(moodle.homework($0)!)?.says == true }, "something to see where nothing is, or the other way round")
        do { try await moodle.inspect(moodle.homework(44)!); check(false, "no error for a copy that doesn't come") } catch { say("WINDOW error: \(error.localizedDescription)") }
        check(moodle.checked(moodle.homework(42)!)?.back.isEmpty == true && moodle.checked(moodle.homework(45)!)?.back.map(\.name) == ["red.pdf"], "the wrong copies: \(moodle.checked(moodle.homework(42)!)?.back.map(\.name) ?? []), \(moodle.checked(moodle.homework(45)!)?.back.map(\.name) ?? [])")
        // What an older app has kept is asked once more.
        moodle.kept.checked?[42]?.back = [Moodle.File(name: "combined.pdf", link: Campus.root + "/webservice/pluginfile.php/1/combined.pdf")]
        try? await moodle.inspect(moodle.homework(42)!)
        check(moodle.checked(moodle.homework(42)!)?.says == false, "the old copy is still there")
        // Still time: then it is something to do, whatever the word says.
        let missing = moodle.checked(moodle.homework(40)!)
        moodle.kept.checked?[34] = missing
        check(moodle.open.map(\.id) == [34] && moodle.row.count == 11 && moodle.row.first?.id == 34, "with time left it isn't something to do")
        moodle.kept.checked?[34] = nil
        // A tap opens the window and brings nothing.
        for (what, by, home, way) in [("the list in a NavigationStack", false, false, 20), ("the list and the slides, without one", false, false, 21), ("a plain window in a NavigationStack", false, false, 22), ("all, over the whole window", false, true, 30), ("all, with the net", false, true, 100), ("the list with the net", false, false, 101)] {
            Traced.way = way
            let inside = home ? AnyView(NavigationStack { FolderView(id: nil, path: .constant([])) }) : way == 20 ? AnyView(NavigationStack { HomeworkList(open: { _ in }).padding() }) : way == 21 ? AnyView(VStack { HomeworkList(open: { _ in }); LectureList(open: { _ in }) }) : way == 22 ? AnyView(NavigationStack { HWPlain() }) : AnyView(HomeworkList(open: { _ in }).padding())
            let host = UIHostingController(rootView: AnyView(inside.environment(store).environment(cloud).environment(ICloud(store)).environment(Reading(store)).environment(Talk()).environment(Tabs())))
            host.traitOverrides.horizontalSizeClass = .regular
            let root = view.window?.rootViewController
            if way == 30 { view.window?.rootViewController = host } else { addChild(host) }
            if way != 30 { host.view.frame = CGRect(x: 0, y: 0, width: 840, height: 800); view.addSubview(host.view); host.didMove(toParent: self) }
            await wait(1.5)
            func find(_ thing: NSObject, _ deep: Int = 0) -> NSObject? {
                if thing.isAccessibilityElement, thing.accessibilityLabel?.contains("Homework 5") == true { return thing }
                guard deep < 60 else { return nil }
                for one in (thing.accessibilityElements as? [NSObject] ?? []) + ((thing as? UIView)?.subviews ?? []) { if let found = find(one, deep + 1) { return found } }
                return nil
            }
            if by { Voices.on(); await wait(0.5); _ = find(host.view)?.accessibilityActivate() } else { NotificationCenter.default.post(name: Notification.Name("HW"), object: 34) }
            await wait(1.5)
            say("WINDOW test \(what): open \(host.presentedViewController != nil)")
            NotificationCenter.default.post(name: Notification.Name("HW"), object: nil)
            if way == 10 { host.presentedViewController?.presentingViewController?.dismiss(animated: true) }
            for turn in 1...4 { await wait(0.5); say("WINDOW test \(turn): \(host.presentedViewController.map { "\(type(of: $0)) by \($0.presentingViewController.map { String(describing: type(of: $0)) } ?? "-")" } ?? "closed")") }
            host.presentedViewController?.dismiss(animated: false)
            await wait(0.5)
            if way == 30 { host.view.window?.rootViewController = root; await wait(0.5) } else {
                host.willMove(toParent: nil); host.view.removeFromSuperview(); host.removeFromParent()
            }
        }
        for way in [Int]() {
            say("WINDOW ======== way \(way)")
            Traced.way = way; Traced.lines = []
            moodle.kept.seen.remove(34)
            await tapped("Homework 5", cloud)
        }
        // The AI finds a place for one, leaves out another, and changes the words of the third.
        stage.plain = """
        ```json
        {"remarks": [{"words": "Good work, but explain your steps more."}, {"words": "Question 2: wrong case of the Master theorem, there is no log factor here.", "page": 1, "left": 100, "top": 300, "right": 300, "bottom": 360}, {"words": "Question 3: the base is missing, and it is ugly", "page": 1, "left": 10, "top": 10, "right": 20, "bottom": 20}]}
        ```
        """
        func said(_ id: UUID) -> [(page: Int, words: String, whole: Bool, tip: CGPoint)] { (store[id]?.pages ?? []).enumerated().flatMap { index, page in (store[id]?.things(page) ?? []).filter { $0.comment?.teacher == true }.map { (index + 1, $0.words, $0.comment?.whole == true, $0.tip) } } }
        do {
            let four = moodle.homework(31)!, came = try await moodle.review(four, store), all = said(book)
            for one in all { say("COMMENT page \(one.page), \(one.whole ? "about all" : "at \(Int(one.tip.x)), \(Int(one.tip.y))"): \(one.words.replacingOccurrences(of: "\n", with: " / "))") }
            check(came == book && all.count == 2, "\(all.count) comments")
            check(all.contains { !$0.whole && $0.page == 1 && $0.words.hasPrefix("Question 2") && $0.words.hasSuffix("here.") }, "the one with a place isn't there")
            check(all.contains { $0.whole && $0.words.contains("Good work, but explain your steps more.") && $0.words.contains("Question 3: the base case is missing.") }, "something the teacher said is lost")
            check(!all.contains { $0.words.contains("ugly") }, "something is made up")
            check(store[book]!.pages.allSatisfy { !Disk.drawing(book, $0).strokes.isEmpty }, "the ink is gone")
            _ = try await moodle.review(four, store)
            check(said(book).count == 2, "they came twice")
            moodle.opened(four)
            await wait(1)
            check(moodle.row.last?.id == 31, "once opened, it isn't last")
            await shot("the comments", AnyView(NavigationStack { NotebookView(id: book, path: .constant([.notebook(book)])).id(book) }), CGSize(width: 1180, height: 820), "en", false)
            // Done elsewhere, and the teacher typed into the PDF.
            let three = moodle.homework(32)!
            guard let other = try await moodle.review(three, store) else { return check(false, "what was handed in isn't there") }
            for one in said(other) { say("COMMENT page \(one.page), \(one.whole ? "about all" : "at \(Int(one.tip.x)), \(Int(one.tip.y))"): \(one.words)") }
            check(store[other]?.pages.count == 2 && said(other).map(\.page) == [1, 2] && said(other).allSatisfy { !$0.whole }, "the notes of the PDF are wrong")
            check(try await moodle.review(moodle.homework(33)!, store) == nil, "a notebook out of nothing")
            // Nothing was said about it, so nothing is laid into it. Opened again, it is the same.
            let count = store.notebooks.count, once = try await moodle.review(moodle.homework(37)!, store), twice = try await moodle.review(moodle.homework(37)!, store)
            check(once != nil && once == twice && store.notebooks.count == count + 1, "opened twice, it is there \(store.notebooks.count - count) times")
        } catch { check(false, "it failed: \(error)") }
        // A red circle without words: the copy itself is shown. What didn't come is an error, and not "no comments".
        stage.plain = "{\"remarks\": []}"
        do {
            let circled = try await moodle.review(moodle.homework(43)!, store)
            check(circled.flatMap { store[$0]?.pages.count } == 2 && circled.flatMap { store[$0]?.name } == "Homework 8 ✓", "the copy with the circle isn't shown")
            let single = try await moodle.review(moodle.homework(35)!, store)
            check(single.flatMap { store[$0]?.name } == "Homework 1 ✓" && single.flatMap { store[$0]?.pages.count } == 2, "the marked copy of a homework that was handed in once isn't shown")
            check(moodle.kept.made[43] != nil && moodle.kept.made[43] != circled, "the user's own is gone")
        } catch { check(false, "the circle: \(error)") }
        do { _ = try await moodle.review(moodle.homework(44)!, store); check(false, "a lost copy is no error") } catch { check(moodle.checked(moodle.homework(44)!)?.laid == false, "it isn't asked again") }
        // The word becomes a grade. Then it is news once again, unless the user is just looking at it.
        func late(_ grade: String) {
            Campus.regraded["39"] = grade
            moodle.kept.checked?[39]?.opened = true
            moodle.kept.checked?[39]?.came = .now.addingTimeInterval(-12 * 86_400)
            moodle.kept.asked?[39] = nil
        }
        late("הוגש")
        await moodle.look(now: true)
        check(!moodle.row.contains { $0.id == 39 } && moodle.checked(moodle.homework(39)!)?.clean == true, "without another grade it is back, or looked at again")
        late("91.00 / 100.00")
        await moodle.look(now: true)
        check(moodle.checked(moodle.homework(39)!)?.grade == "91" && moodle.back.new.contains { $0.id == 39 }, "a later grade is no news: \(moodle.checked(moodle.homework(39)!)?.grade ?? "none"), \(moodle.back.new.map(\.id))")
        late("92.00 / 100.00")
        try? await moodle.inspect(moodle.homework(39)!)
        check(moodle.checked(moodle.homework(39)!)?.grade == "92" && moodle.checked(moodle.homework(39)!)?.opened == true, "it goes away from under the finger")
        // Without an AI nobody reads the red circle, but it can be seen.
        Key.allow(.claude, false)
        do {
            let ready = Job.answers.ready, seen = try await moodle.review(moodle.homework(45)!, store)
            check(!ready && seen.flatMap { store[$0]?.name } == "Homework 10 ✓", "without an AI (\(ready)) the copy isn't shown: \(seen.flatMap { store[$0]?.name } ?? "nothing")")
        } catch { check(false, "without an AI: \(error.localizedDescription)") }
        Key.allow(.claude, true)
        // Without an answer, everything is still there.
        stage.plain = "I can't do that."
        let none = (try? await Placing.find(moodle.checked(moodle.homework(31)!)!, in: store[book]!, moodle)) ?? []
        check(none.count == 1 && none[0].place == nil && none[0].words.contains("Question 3: the base case"), "without the AI something is lost")
        // An empty library says how to begin, also when something was checked long ago.
        for one in store.notebooks { store.delete(.notebook(one.id)) }
        for one in store.folders(in: nil) { store.delete(.folder(one.id)) }
        moodle.kept.hidden.formUnion(moodle.row.map(\.id))
        moodle.kept.lectures = []
        await shot("an empty library, and one of long ago", AnyView(NavigationStack { FolderView(id: nil, path: .constant([])) }), CGSize(width: 840, height: 600), "en", false)
        check(Campus.strangers.isEmpty, "the sign-in went to \(Campus.strangers)")
        moodle.signOut()
        check(moodle.row.isEmpty, "something is left after signing out")
        say("moodle feedback: \(wrong) things wrong")
    }

    private func tapped(_ name: String, _ cloud: Cloud) async {
        let host = UIHostingController(rootView: AnyView(NavigationStack { FolderView(id: nil, path: .constant([])) }.environment(store).environment(cloud).environment(ICloud(store)).environment(Reading(store)).environment(Talk()).environment(Tabs())))
        host.traitOverrides.horizontalSizeClass = .regular
        addChild(host)
        host.view.frame = CGRect(x: 0, y: 0, width: 840, height: 800)
        view.addSubview(host.view)
        host.didMove(toParent: self)
        Voices.on()
        await wait(1.5)
        func look(_ thing: NSObject, _ deep: Int = 0, _ name: String) -> NSObject? {
            if thing.isAccessibilityElement, thing.accessibilityLabel?.contains(name) == true { return thing }
            guard deep < 60 else { return nil }
            for one in (thing.accessibilityElements as? [NSObject] ?? []) + ((thing as? UIView)?.subviews ?? []) { if let found = look(one, deep + 1, name) { return found } }
            return nil
        }
        let before = (store.notebooks.count, Campus.asked.count), button = look(host.view, 0, name)
        say("WINDOW tapped \(button?.accessibilityLabel ?? "nothing"): \(button?.accessibilityActivate() == true)")
        await wait(1.2)
        if let window = (presentedViewController ?? host.presentedViewController)?.view { shots.append(("the window itself", UIGraphicsImageRenderer(size: window.bounds.size).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: false) })) }
        check(presentedViewController != nil || host.presentedViewController != nil, "the window doesn't open")
        check(before == (store.notebooks.count, Campus.asked.count), "something was brought by a tap alone")
        // "Hide" is in the window: it goes, and the homework with it.
        if CommandLine.arguments.contains("late") { await wait(4) }
        let moodle = Moodle.shared, count = moodle.row.count, hide = (presentedViewController ?? host.presentedViewController).flatMap { look($0.view, 0, "Hide") }
        say("WINDOW hide: \(hide?.accessibilityActivate() == true)")
        for turn in [1, 2, 4, 8, 12] {
            await wait(0.6)
            say("WINDOW \(turn) later: \(moodle.row.count) of \(count), hidden \(moodle.kept.hidden), above \([presentedViewController, host.presentedViewController].compactMap { $0 }.map { "\($0.isBeingDismissed) \($0.isBeingPresented) \($0.transitionCoordinator != nil)" })")
        }
        check(moodle.row.count == count - 1 && !moodle.row.contains { $0.name == name } && presentedViewController == nil && host.presentedViewController == nil, "it isn't hidden, or the window is still there")
        moodle.showAll()
        presentedViewController?.dismiss(animated: false)
        await wait(0.5)
        for line in Traced.lines.filter { !$0.contains("asked") } { say("WINDOW trace \(line)") }
        // For comparison: does a plain small window close here at all, when what opened it is set back?
        for inside in [Bool]() {
            let plain = UIHostingController(rootView: PlainBubbleCheck(inside: inside))
            addChild(plain); plain.view.frame = CGRect(x: 0, y: 0, width: 400, height: 400); view.addSubview(plain.view); plain.didMove(toParent: self)
            for turn in 1...8 {
                await wait(0.5)
                say("WINDOW plain \(inside ? "in the row" : "alone") \(turn): \([presentedViewController, plain.presentedViewController].compactMap { $0 }.count)")
            }
            plain.presentedViewController?.dismiss(animated: false)
            await wait(0.3)
            plain.willMove(toParent: nil); plain.view.removeFromSuperview(); plain.removeFromParent()
        }
        host.willMove(toParent: nil)
        host.view.removeFromSuperview()
        host.removeFromParent()
    }

    /// "moodle slides": new slides appear by themselves, and nothing else does. Once opened they are a notebook and no longer new.
    private func sliding(_ cloud: Cloud, _ reading: Reading, _ shot: (String, AnyView, String, Bool) async -> Void) async {
        for (title, file, part, yes) in [("Lecture 1", "l1.pdf", "", true), ("הרצאה 3", "a.pdf", "שיעורי בית", true), ("Chapter 4", "ch4.pdf", "Week 4", true), ("Examples of graphs", "examples.pdf", "", true), ("x", "week.pptx", "Homework", true),
                                         ("HW3_sol", "hw3_sol.pdf", "", false), ("תרגיל 2", "b.pdf", "", false), ("פתרון תרגול 2", "c.pdf", "", false), ("Sheet 6", "sheet.pdf", "Homework", false), ("סילבוס", "s.pdf", "", false), ("Data", "data.csv", "", false), ("Recitation 5", "rec5.pdf", "", true)] {
            check(Moodle.taught(title, file, part) == yes, "\(title), \(file) in “\(part)” is\(yes ? "n't" : "") taken for slides")
        }
        check((try? JSONDecoder().decode(Moodle.Kept.self, from: Data(#"{"courses":[],"homework":[],"done":[1],"seen":[],"hidden":[],"made":{},"last":{}}"#.utf8)))?.done == [1], "what was kept before can't be read")
        let moodle = Moodle.shared
        Campus.token = "secret+/token"
        moodle.pretend()
        moodle.signOut()
        (Campus.token, Campus.week) = ("secret+/token", 1)
        moodle.pretend()
        for one in store.notebooks { store.delete(.notebook(one.id)) }
        for one in store.folders(in: nil) { store.delete(.folder(one.id)) }
        let algorithms = store.addFolder("Algorithms", in: nil)
        for name in ["Graphs", "Trees"] { let one = make(1, down: false); store.update(one) { ($0.name, $0.folder) = (name, algorithms.id) } }
        func look(_ week: Int) async { Campus.week = week; await moodle.look(now: true); await wait(1.5); say("SLIDES week \(week): \(moodle.lectures.map(\.name)), pictures \(Larder.shared.pictures.count), trouble \(moodle.trouble ?? "none")") }
        func has(_ names: [String], _ what: String) { check(moodle.lectures.map(\.name) == names, "\(what): \(moodle.lectures.map(\.name))") }
        await look(1)
        has(["Lecture 2"], "the first time")
        await look(2)
        check(Set(moodle.lectures.map(\.name)) == ["Lecture 2", "Lecture 3: Shortest paths", "rec 4", "הרצאה 4 - נרמול סכמות"] && moodle.lectures.last?.name == "Lecture 2", "a week later")
        check(Larder.shared.pictures.count == 4, "\(Larder.shared.pictures.count) pictures")
        await shot("new slides", AnyView(NavigationStack { FolderView(id: nil, path: .constant([])) }), "en", false)
        await shot("new slides, in Hebrew and dark", AnyView(NavigationStack { FolderView(id: nil, path: .constant([])) }), "he", true)
        guard let three = moodle.lectures.first(where: { $0.module == 605 }), let four = moodle.lectures.first(where: { $0.module == 606 }), moodle.lectures.count == 4 else { return say("moodle slides: \(wrong) things wrong") }
        let first = moodle.lectures[0].id
        moodle.move(lecture: first, at: 2)
        check(moodle.lectures[2].id == first && moodle.lectures.count == 4, "not moved")
        do {
            let before = Campus.asked.filter { $0 == "lecture3.pdf" }.count, book = try await moodle.bring(three, store)
            check(before == 1 && Campus.asked.filter { $0 == "lecture3.pdf" }.count == 1, "it was brought again")
            check(store[book]?.pages.count == 3 && store[book]?.name == "Lecture 3: Shortest paths" && store[book]?.folder == algorithms.id, "\(store[book]?.name ?? "none"), \(store[book]?.pages.count ?? 0) pages, in \(store.pathName(store[book]?.folder))")
        } catch { check(false, "it didn't come: \(error)") }
        moodle.hide(four)
        await look(2)
        check(!moodle.lectures.contains { [605, 606].contains($0.module) } && moodle.lectures.count == 2, "what was opened or hidden is back")
        await look(3)
        has(["הרצאה 4 - נרמול סכמות"], "one was taken away, and one put there again")
        await look(4)
        has(["Chapter 5", "הרצאה 4 - נרמול סכמות"], "another week")
        // The AI knows of them too.
        let shelf = Shelf(store: store, cloud: cloud, reading: reading, id: nil), list = await shelf.act("courses", [:]) { _ in }
        say("courses: " + list.replacingOccurrences(of: "\n", with: " / "))
        check(list.contains("# New slides") && list.contains("“Chapter 5”"), "the AI doesn't know of them")
        if let tag = moodle.lectures.first?.file.tag { say("fetch: " + (await shelf.act("fetch", ["files": [tag]]) { _ in }).replacingOccurrences(of: "\n", with: " / ")) }
        has(["הרצאה 4 - נרמול סכמות"], "the AI brought one")
        // Every one shows its first slide, not only the newest four.
        await look(5)
        for _ in 0..<20 where Larder.shared.pictures.count < 7 { await wait(0.5) }
        for one in moodle.lectures {
            let picture = Larder.shared.pictures[one.file.tag]
            say("PICTURE \(one.name), \(one.file.name): \(picture.map { "\($0.size)" } ?? "none")")
            check((picture == nil) == (one.file.name == "broken.pptx"), "\(one.file.name) has \(picture == nil ? "no" : "a") picture")
            if one.file.name.hasPrefix("deck"), let shown = picture?.cgImage, let top = shown.cropping(to: CGRect(x: shown.width / 2, y: shown.height / 10, width: 1, height: 1)) {
                var dot = [UInt8](repeating: 0, count: 4)
                CGContext(data: &dot, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.draw(top, in: CGRect(x: 0, y: 0, width: 1, height: 1))
                check(dot[1] > dot[0], "\(one.file.name) doesn't show its first slide: \(dot)")
            }
        }
        check(moodle.lectures.count == 8, "\(moodle.lectures.count) new slides")
        let brought = Campus.asked.filter { $0 == "broken.pptx" }.count
        await shot("many new slides", AnyView(NavigationStack { FolderView(id: nil, path: .constant([])) }), "en", false)
        await look(5)
        check(brought == 1 && Campus.asked.filter { $0 == "broken.pptx" }.count == 1 && Campus.asked.filter { $0 == "deck one.pptx" }.count == 1, "something was brought again")
        check(Campus.strangers.isEmpty, "the sign-in went to \(Campus.strangers)")
        moodle.signOut()
        check(moodle.lectures.isEmpty && Larder.shared.pictures.isEmpty, "something is left after signing out")
        say("moodle slides: \(wrong) things wrong")
    }

    /// "moodle glide": does a homework move as one thing with the left menu? In every picture, how far its words are from where
    /// they belong beside its leaf. And whether its names fit.
    private func gliding() async {
        for (name, long) in [("מבני נתונים להנדסת תוכנה ומערכות מידע מתקדמות סמ 1", 3), ("בסיסי נתונים 202-1-9999 סמסטר א' תשפ״ז", 1), ("מבוא לבינה מלאכותית (קבוצה 2)", 2), ("Introduction to Probability and Statistics for Engineers 2 / הסתברות למהנדסים 2", 2), ("Calculus 2", 1), ("2026-1 | Operating Systems - Semester B", 1), ("Semantics", 1), ("אלגברה לינארית 1", 1), ("סמינר בקבוצות", 1), ("202-1-9999", 1), ("Линейная алгебра и геометрия, группа 3", 2), ("Drawing (sketches)", 1)] {
            let all = Short.course(name)
            say("SHORT \(name) = \(all)")
            check(all.count >= long && !all.contains(""), "\(name) isn't shortened")
        }
        // All names of a long list, as often as it is made anew.
        let names = (0..<44).map { "עבודת בית \($0) - רשתות נוירונים, רגרסיה לוגיסטית והערכת מודלים" }, courses = (0..<44).map { _ in "מבני נתונים להנדסת תוכנה ומערכות מידע מתקדמות סמ 1" }
        for turn in 1...3 { say("SHORT \(turn): 44 names take \(ContinuousClock().measure { for (one, other) in zip(names, courses) { _ = (Short.homework(one), Short.course(other)) } })") }
        say("SHORT homework = \(Short.homework("עבודת בית 2 - רשתות נוירונים, רגרסיה לוגיסטית והערכת מודלים")), \(Short.homework("Homework assignment number 5"))")
        UserDefaults.standard.set(true, forKey: "welcomed")
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        First.shared.done()
        high = true
        Campus.token = "secret+/token"
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store), home = Home.shared, moodle = Moodle.shared, right = CommandLine.arguments.contains("right")
        for one in store.notebooks { store.delete(.notebook(one.id)) }
        for one in store.folders(in: nil) { store.delete(.folder(one.id)) }
        for index in 0..<8 { let book = make(1, down: false); store.update(book) { $0.name = "Notebook \(index)" }; store.touch(book) }
        for index in 0..<4 { _ = store.addFolder("Semester \(index + 1)", in: nil) }
        moodle.pretend()
        await moodle.look(now: true)
        check(moodle.open.count == 4, "\(moodle.open.count) homeworks")
        // "moodle glide many": everything is shown, also 40 that were checked long ago. Does the menu stay as smooth with them?
        let many = CommandLine.arguments.contains("many")
        if many, let one = moodle.open.first {
            var kept = moodle.kept
            for index in 0..<40 {
                let old = Date.now.addingTimeInterval(-Double(20 + index) * 86_400)
                kept.homework.append(Moodle.Homework(id: 9000 + index, module: 9000 + index, course: kept.homework[index % kept.homework.count].course, name: "\(one.name) \(index)", due: old, changed: old, words: "", files: []))
                kept.checked = (kept.checked ?? [:]).merging([9000 + index: Moodle.Checked(grade: "\(60 + index)", whole: "\(60 + index) / 100", words: "", back: [], handed: [], when: old, came: old)]) { $1 }
            }
            moodle.kept = kept
            check(moodle.older.count == 40, "\(moodle.older.count) old ones")
            Campus.whole = true
        }
        home.open = true
        for size in [CGSize(width: 820, height: 1000), CGSize(width: 1180, height: 820)] where size.width > 1000 || !CommandLine.arguments.contains("often") {
            let host = UIHostingController(rootView: AnyView(LibraryView().environment(store).environment(cloud).environment(icloud).environment(reading).environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)))
            host.traitOverrides.activeAppearance = .active
            host.traitOverrides.horizontalSizeClass = .regular
            host.traitOverrides.layoutDirection = right ? .rightToLeft : .leftToRight
            addChild(host)
            view.window?.frame.size = CGSize(width: size.width, height: size.height + 80)
            host.view.frame = CGRect(origin: .zero, size: size)
            view.addSubview(host.view)
            host.didMove(toParent: self)
            await wait(2.5)
            func shot(_ name: String) {
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                shots.append((name, UIGraphicsImageRenderer(size: size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) }))
            }
            shot("\(Int(size.width)) wide, menu \(home.open ? "open" : "closed")")
            /// Everything that is drawn, and where it is in this picture.
            func place(_ layer: CALayer) -> CGRect {
                let top = host.view.layer
                return (layer.presentation() ?? layer).convert((layer.presentation() ?? layer).bounds, to: top.presentation() ?? top)
            }
            func drawn(_ layer: CALayer) -> [CALayer] { [layer] + (layer.sublayers ?? []).flatMap(drawn) }
            // The round button stays where it is, and a homework may lie under it.
            let round = CGRect(x: right ? 0 : size.width - 100, y: size.height - 100, width: 100, height: 100)
            func rows() -> [(leaf: CALayer, words: [(CALayer, Double, Double)])] {
                let all = drawn(host.view.layer).filter { !$0.isHidden }.map { ($0, place($0)) }
                var leaves: [(CALayer, CGRect)] = []
                for one in all where abs(one.1.width - 48) < 2 && abs(one.1.height - 62) < 2 && !leaves.contains(where: { abs($0.1.minX - one.1.minX) < 3 && abs($0.1.minY - one.1.minY) < 3 }) { leaves.append(one) }
                return leaves.map { leaf in
                    let area = (right ? CGRect(x: leaf.1.maxX - 238, y: leaf.1.minY - 1, width: 240, height: 64) : CGRect(x: leaf.1.minX - 1, y: leaf.1.minY - 1, width: 240, height: 64))
                    return (leaf.0, all.filter { $0.0 !== leaf.0 && area.contains($0.1) && $0.1.width > 3 && $0.1.width < 200 && ($0.0.sublayers ?? []).isEmpty && !round.contains(CGPoint(x: $0.1.midX, y: $0.1.midY)) }.map { ($0.0, $0.1.minX - leaf.1.minX, $0.1.minY - leaf.1.minY) })
                }
            }
            // "moodle glide carry": a homework is held and carried over another. It is the homework itself that moves, under the
            // finger, and there is never a second one. The others make room before it is let go.
            if CommandLine.arguments.contains("carry") {
                func leaves() -> [(layer: CALayer, box: CGRect)] {
                    var all: [(CALayer, CGRect)] = []
                    for one in drawn(host.view.layer) where !one.isHidden {
                        let box = place(one)
                        if abs(box.width - 50) < 4, abs(box.height - 64) < 5, !all.contains(where: { abs($0.1.midX - box.midX) < 3 && abs($0.1.midY - box.midY) < 3 }) { all.append((one, box)) }
                    }
                    return all.sorted { ($0.1.midY / 40).rounded() != ($1.1.midY / 40).rounded() ? $0.1.midY < $1.1.midY : right ? $0.1.midX > $1.1.midX : $0.1.midX < $1.1.midX }
                }
                func presented() -> UIViewController? { var top: UIViewController? = view.window?.rootViewController; while let next = top?.presentedViewController { top = next }; return top === view.window?.rootViewController ? nil : top }
                moodle.kept.order = nil
                await wait(0.6)
                for (one, other, hold, done) in [(0, 1, 0.5, true), (1, 0, 0.5, true), (0, 3, 0.5, true), (3, 1, 0.5, true), (2, 0, 0.0, false)] {
                    let before = moodle.open.map(\.id), all = leaves()
                    guard all.count == 4 else { check(false, "\(all.count) leaves"); break }
                    let from = CGPoint(x: all[one].box.midX + (right ? -60 : 60), y: all[one].box.midY), to = CGPoint(x: from.x + all[other].box.midX - all[one].box.midX, y: from.y + all[other].box.midY - all[one].box.midY + 6)
                    var wanted = before
                    wanted.insert(wanted.remove(at: one), at: other)
                    var most = 0, far = 0.0, early: [Int] = [], taken = false
                    await play([Glide(from: from, to: to, start: 0.06 + hold, long: 0.7, lift: 0.5)]) { now in
                        let part = min(max((now - 0.06 - hold) / 0.7, 0), 1)
                        most = max(most, leaves().count)
                        if part > 0.2 {
                            let box = place(all[one].layer)
                            far = max(far, hypot(box.midX - all[one].box.midX - (to.x - from.x) * part, box.midY - all[one].box.midY - (to.y - from.y) * part))
                        }
                        if part > 0.45, !taken, hold > 0 { taken = true; shot("\(Int(size.width)), \(one + 1) on its way to \(other + 1)") }
                        if now > 1.15 + hold { early = moodle.open.map(\.id) }
                    }
                    let asked = presented() != nil
                    await wait(0.8)
                    say("CARRY \(Int(size.width)) \(one + 1) to \(other + 1), held \(hold): \(before) is \(moodle.open.map(\.id)), before it was let go \(early), at most \(most) leaves, \(Int(far)) points from the finger")
                    if done { check(moodle.open.map(\.id) == wanted && early == wanted && most <= 4 && far < 40, "it isn't carried well") } else { check(moodle.open.map(\.id) == before, "a swipe carries it") }
                    check(!asked && !Upward.busy, "something is left: asked \(asked), busy \(Upward.busy)")
                }
                // Held, and let go where it is: nothing happens.
                let order = moodle.open.map(\.id)
                if let box = leaves().first?.box {
                    let spot = CGPoint(x: box.midX + (right ? -60 : 60), y: box.midY)
                    await play([Glide(from: spot, to: spot, start: 0.06, long: 0.5, lift: 0.1)])
                    await wait(1)
                    check(presented() == nil && moodle.open.map(\.id) == order, "holding one without moving it does something")
                    shot("\(Int(size.width)), held and let go")
                    if let top = presented() { shots.append(("what came up", UIGraphicsImageRenderer(size: top.view.window?.bounds.size ?? size).image { _ in top.view.window?.drawHierarchy(in: top.view.window?.bounds ?? .zero, afterScreenUpdates: false) })) }
                    presented()?.dismiss(animated: false)
                    await wait(0.5)
                }
                host.willMove(toParent: nil)
                host.view.removeFromSuperview()
                host.removeFromParent()
                continue
            }
            // "moodle glide often": only slow pulls, many of them. With "homework" they begin on one of those. Whether each is understood, and what the app knew of it.
            if CommandLine.arguments.contains("often") {
                var missed = 0
                for round in 0..<60 {
                    let opens = !home.open, ear = Ear(), still = Still(), long = [0.45, 0.8, 0.8][round / 2 % 3]
                    ear.close = true
                    still.start()
                    let from = opens ? 330.0 : 700, to = opens ? 570.0 : 460, y = CommandLine.arguments.contains("homework") ? rows().map { place($0.leaf).midY }.min() ?? 0 : size.height - 90
                    await play([Glide(from: CGPoint(x: right ? size.width - from : from, y: y), to: CGPoint(x: right ? size.width - to : to, y: y + 3), start: 0.02, long: long, lift: 0)], ear)
                    await wait(0.7)
                    still.stop()
                    if home.open != opens { missed += 1 }
                    // What is told of a good one too, to compare.
                    if home.open != opens ? missed < 4 : round == 5 || round == 9 { for line in lately.prefix(40) { say("      " + line) } }
                    lately = []
                    say("    \(home.open == opens ? "understood" : "MISSED") \(opens ? "in" : "out") \(long), stood still \(still.longest): " + ear.told.filter { home.open != opens || $0.contains(" after ") }.joined(separator: "; "))
                    await wait(CommandLine.arguments.contains("rest") ? 2.5 : 0.5)
                }
                say("often \(Int(size.width)): \(missed) of 60 missed, homework at \(rows().map { Int(place($0.leaf).midY) }), in the order \(moodle.open.map(\.id))")
                host.willMove(toParent: nil)
                host.view.removeFromSuperview()
                host.removeFromParent()
                continue
            }
            for (name, long) in [("quick", 0.1), ("slow", 0.45), ("button", 0)] {
                var most = 0.0, pictures = 0, moved = 0.0, lost = 0, gaps: [Double] = [], worst = ""
                for _ in 0..<4 {
                    let opens = !home.open, now = rows(), meter = Meter()
                    let starts = now.map { place($0.leaf).minX }
                    let still = Still()
                    check((many ? now.count > 8 : now.count == 4) && now.allSatisfy { $0.words.count >= (many ? 1 : 4) }, "found \(now.map(\.words.count))")
                    meter.each = {
                        pictures += 1
                        for (index, row) in now.enumerated() {
                            let leaf = place(row.leaf)
                            moved = max(moved, abs(leaf.minX - starts[index]))
                            for word in row.words {
                                if word.0.superlayer == nil { lost += 1; continue }
                                let there = place(word.0), apart = max(abs(there.minX - leaf.minX - word.1), abs(there.minY - leaf.minY - word.2))
                                // What can't be seen may be anywhere.
                                guard !many || host.view.bounds.intersects(leaf) || host.view.bounds.intersects(there) else { continue }
                                if apart > most { (most, worst) = (apart, "row \(index) of \(now.count), leaf \(leaf.integral), word \(there.integral), it was \(Int(word.1)), \(Int(word.2)) from it") }
                            }
                        }
                    }
                    meter.start()
                    still.start()
                    if long > 0 {
                        let from = opens ? 330.0 : 700, to = opens ? 570.0 : 460, y = size.height - 90
                        await play([Glide(from: CGPoint(x: right ? size.width - from : from, y: y), to: CGPoint(x: right ? size.width - to : to, y: y + 3), start: 0.02, long: long, lift: 0)])
                    } else { home.toggle(false) }
                    await wait(0.7)
                    meter.stop()
                    still.stop()
                    gaps += still.gaps
                    check(home.open == opens, "\(name): the menu didn't \(opens ? "open" : "close"), and the Mac stood still for \(still.longest) ms")
                    await wait(0.5)
                }
                say("GLIDE \(Int(size.width)) \(name): at most \(String(format: "%.2f", most)) points apart in \(pictures) pictures, moved by \(Int(moved)), lost \(lost), longest stops \(gaps.sorted(by: >).prefix(8).map { String(format: "%.0f", $0) }.joined(separator: ", ")) ms, \(gaps.filter { $0 > 25 }.count) of \(gaps.count) over 25\(most < 0.51 ? "" : ", worst: " + worst)")
                check(moved > 100 && most < 0.51, "\(name): the parts of a homework are \(most) points apart")
            }
            home.toggle(false)
            await wait(1)
            shot("\(Int(size.width)) wide, menu \(home.open ? "open" : "closed")")
            home.toggle(false)
            await wait(1)
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }
        say("moodle glide: \(wrong) things wrong")
    }

    func moodle() async {
        if CommandLine.arguments.contains("glide") { return await gliding() }
        if Campus.heavy { return await heavily() }
        UserDefaults.standard.set(true, forKey: "welcomed")
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        First.shared.done()
        high = true
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store), moodle = Moodle.shared
        for folder in store.folders(in: nil) { store.delete(.folder(folder.id)) }
        for one in store.notebooks { store.delete(.notebook(one.id)) }
        for one in store.documents { store.delete(.document(one.id)) }
        func shot(_ name: String, _ all: some View, _ size: CGSize = CGSize(width: 840, height: 900), _ language: String = "en", dark: Bool = false) async {
            let right = language == "he"
            let host = UIHostingController(rootView: AnyView(all.environment(store).environment(cloud).environment(icloud).environment(reading).environment(Talk()).environment(Tabs())
                .environment(\.locale, Locale(identifier: language)).environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)))
            host.traitOverrides.layoutDirection = right ? .rightToLeft : .leftToRight
            host.traitOverrides.activeAppearance = .active
            host.traitOverrides.horizontalSizeClass = size.width < 600 ? .compact : .regular
            host.traitOverrides.userInterfaceStyle = dark ? .dark : .light
            addChild(host)
            host.view.frame = CGRect(origin: .zero, size: size)
            view.addSubview(host.view)
            host.didMove(toParent: self)
            await wait(1.2)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            shots.append((name, UIGraphicsImageRenderer(size: size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) }))
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }

        if CommandLine.arguments.contains("feedback") { return await feeding(cloud) { await shot($0, $1, $2, $3, dark: $4) } }
        if CommandLine.arguments.contains("slides") { return await sliding(cloud, reading) { await shot($0, $1, CGSize(width: 840, height: 900), $2, dark: $3) } }

        // Signing in: the address, and what comes back.
        let way = Campus.root + "/auth/saml2/login.php?wants&idp=abc&passive=off"
        do {
            let start = try Moodle.start(Campus.root, Campus.root + "/admin/tool/mobile/launch.php", 1, [way])
            let items = URLComponents(url: start.url, resolvingAgainstBaseURL: false)?.queryItems ?? [], after = items.first { $0.name == "wantsurl" }?.value ?? ""
            say("start \(start.url.absoluteString.prefix(300))")
            check(items.contains { $0.name == "idp" && $0.value == "abc" } && items.contains { $0.name == "passive" } && items.filter { $0.name == "wants" }.count == 1, "the way to the university is broken")
            check(after.hasPrefix(Campus.root + "/admin/tool/mobile/launch.php?") && after.contains("passport=\(start.passport)") && after.contains("service=moodle_mobile_app") && after.contains("urlscheme=moodlemobile"), "it doesn't lead back: \(after)")
            let mine = Insecure.MD5.hash(data: Data((Campus.root + start.passport).utf8)).map { String(format: "%02x", $0) }.joined()
            func back(_ who: String, _ rest: String) -> URL { URL(string: "moodlemobile://token=" + Data((who + rest).utf8).base64EncodedString())! }
            for rest in [":::abcdef", ":::abcdef1:::private", ":::abcdef12:::p"] { check(Moodle.token(back(mine, rest), start)?.hasPrefix("abcdef") == true, "the sign-in isn't read: \(rest)") }
            check(Moodle.token(back("0123", ":::abcdef"), start) == nil && Moodle.token(URL(string: "moodlemobile://token=")!, start) == nil && Moodle.token(URL(string: "moodlemobile://x")!, start) == nil, "somebody else's sign-in is taken")
            check((try? Moodle.start(Campus.root, "https://elsewhere.example/launch.php", 2, [])) == nil, "it goes to another place")
            check((try? Moodle.start(Campus.root, nil, 1, [])) == nil, "it goes on without a way")
        } catch { check(false, "no start: \(error)") }
        // Any university: where its Moodle may be, and the ways in.
        check(Moodle.roots("page.example") == ["https://page.example", "https://page.example/moodle"], "roots \(Moodle.roots("page.example"))")
        check(Moodle.roots(" http://a.example/x/login/index.php?a=b#c ") == ["https://a.example/x", "https://a.example", "https://a.example/moodle"], "roots \(Moodle.roots("http://a.example/x/login/index.php?a=b#c"))")
        check(["", "Harvard", "a b.example", "ftp://a.example", "me@a.example", "end.", ".com"].allSatisfy { Moodle.roots($0).isEmpty }, "nonsense is taken for an address")
        check(School.found("").count > 20 && School.found("tu berlin").map(\.host) == ["isis.tu-berlin.de"] && School.found("בן גוריון").first == .first && School.found("lausanne epfl").count == 1 && School.found("Nowhere").isEmpty, "the list doesn't find: \(School.found("tu berlin").map(\.name))")
        func typed(_ text: String) -> School { School.found(text).first ?? .first }
        for (text, root, doors, more) in [("page.example", "https://page.example", 1, ""), ("under.example", "https://under.example/moodle", 1, ""), ("both.example", "https://both.example", 2, "oauthsso=4"), ("moved.example/my/", "https://www.moved.example", 1, "")] {
            do {
                let (place, site, ways) = try await Moodle.trial(typed(text))
                let start = try Moodle.start(site.wwwroot, site.launchurl, site.typeoflogin, ways[0].ways ?? [])
                say("WAY \(text): \(place.name), \(ways.count) ways, \(start.url.absoluteString)")
                check(site.wwwroot == root && ways.count == doors && start.url.absoluteString.hasPrefix(root + "/admin/tool/mobile/launch.php?service=moodle_mobile_app") && (more.isEmpty || start.url.absoluteString.contains(more)), "the way in is wrong: \(text)")
            } catch { check(false, "\(text): \(error.localizedDescription)") }
        }
        do {
            let (_, site, ways) = try await Moodle.trial(typed("word.example"))
            check(ways.count == 1 && ways[0].ways == nil, "a password isn't asked for")
            check(try await Moodle.token(site.wwwroot, " dana+1 ", "p&w=1 +ü") == "abc", "the password doesn't arrive")
            do { _ = try await Moodle.token(site.wwwroot, "dana", "no"); check(false, "a wrong password is taken") } catch { check(error.localizedDescription == "Wrong username or password.", "wrong password: \(error.localizedDescription)") }
        } catch { check(false, "word.example: \(error.localizedDescription)") }
        for text in ["nothing.example", "plain.example"] { check((try? await Moodle.trial(typed(text))) == nil, "\(text) is taken") }
        let bgu = Moodle.doors(.init(wwwroot: Campus.root, sitename: nil, enablemobilewebservice: 1, typeoflogin: 1, launchurl: nil, showloginform: 1, identityproviders: [.init(name: "BGU 365 SSO", url: way)]), .first)
        check(bgu.count == 1 && bgu[0].ways == [way], "Ben-Gurion is asked which way")
        await shot("settings, not signed in", NavigationStack { MoodlePage() }, CGSize(width: 600, height: 700))
        await shot("settings, not signed in, in Hebrew", NavigationStack { MoodlePage() }, CGSize(width: 600, height: 700), "he")

        // What there is to do.
        Campus.token = "secret+/token"
        moodle.pretend()
        await moodle.look(now: true)
        say("homework: \(moodle.open.map(\.name)), trouble \(moodle.trouble ?? "none"), asked \(Campus.asked)")
        check(moodle.open.map(\.id) == [11, 21, 13, 24, 26, 27, 28, 22], "not the right homework, or not in order")
        check(moodle.person == "Dana Levi" && moodle.course(2)?.name == "Databases & Queries", "names are wrong: \(moodle.course(2)?.name ?? "none")")
        guard let five = moodle.homework(11), let three = moodle.homework(21), let six = moodle.homework(13), let broken = moodle.homework(24), let undated = moodle.homework(22) else { return check(false, "homework is missing") }
        check(five.files.map(\.name) == ["hw5.pdf", "graph.png", "starter.zip"], "files: \(five.files.map(\.name))")
        check(three.words == "כתבו שאילתה <SQL>\nבזוגות.", "words: \(three.words)")
        let algorithms = store.addFolder("Algorithms", in: store.addFolder("Semester 3", in: nil).id)
        for name in ["Graphs", "Trees"] { let one = make(1, down: false); store.update(one) { ($0.name, $0.folder) = (name, algorithms.id) } }
        await shot("the main page", NavigationStack { FolderView(id: nil, path: .constant([])) })
        await shot("the main page, in Hebrew and dark", NavigationStack { FolderView(id: nil, path: .constant([])) }, CGSize(width: 840, height: 900), "he", dark: true)

        Themes.shared.now = .mint
        await shot("mint", NavigationStack { FolderView(id: nil, path: .constant([])) })
        Themes.shared.now = .classic
        // In another order.
        let usual = moodle.open.map(\.id)
        moodle.move(22, to: 11)
        check(moodle.open.map(\.id) == [22] + usual.dropLast() && moodle.kept.order != nil, "not moved to the front: \(moodle.open.map(\.id))")
        for _ in 1...2 { moodle.move(22, at: 3) }
        check(moodle.open.map(\.id).prefix(4) == [11, 21, 13, 22], "not moved back: \(moodle.open.map(\.id))")
        await moodle.look(now: true)
        check(moodle.open.map(\.id).prefix(4) == [11, 21, 13, 22], "the order doesn't last: \(moodle.open.map(\.id))")
        // Carried back to where it was, it goes on by deadline.
        moodle.move(22, at: usual.firstIndex(of: 22)!)
        check(moodle.open.map(\.id) == usual && moodle.kept.order == nil, "not by deadline again: \(moodle.open.map(\.id)), \(usual)")

        // A tap.
        do {
            let book = try await moodle.bring(five, five.files, store).book
            check(store[book]?.pages.count == 4 && store[book]?.name == "Homework 5" && store[book]?.open == 0, "\(store[book]?.pages.count ?? 0) pages, open \(store[book]?.open ?? -1)")
            check(store.pathName(store[book]?.folder) == "Semester 3 › Algorithms", "it lies in \(store.pathName(store[book]?.folder))")
            check(store.documents(in: algorithms.id).map(\.name) == ["starter.zip"], "beside it: \(store.documents(in: algorithms.id).map(\.name))")
            check(!moodle.isNew(five) && moodle.notebook(five, store) == book, "it is still new")
            check(try await moodle.bring(five, five.files, store).book == book && store.notebooks.count == 3, "a second tap makes a second one")
            // Moved elsewhere: the next one follows.
            let other = store.addFolder("Algo", in: nil)
            store.move(.notebook(book), to: other.id)
            let near = try await moodle.beside(six)
            check(near.all.map(\.name) == ["sheet.pdf", "sheet7.pdf"] && near.likely.map(\.name) == ["sheet.pdf"], "beside it lie \(near.all.map(\.name)), likely \(near.likely.map(\.name))")
            let next = try await moodle.bring(six, Array(near.likely), store).book
            check(store[next]?.folder == other.id, "the next one doesn't follow into the folder")
            // Only words, in a course without a folder.
            let words = try await moodle.bring(three, [], store).book
            check(store.pathName(store[words]?.folder) == "Databases & Queries" && store[words]?.pages.count == 1 && store[words]?.papers.count == 1, "words became \(store[words]?.pages.count ?? 0) pages in \(store.pathName(store[words]?.folder))")
            if let page = store[words]?.pages.first, let drawn = Papers.page(words, store[words]?.print(page)) { shots.append(("only words", Papers.image(drawn, CGSize(width: 420, height: 594)))) }
        } catch { check(false, "bringing it failed: \(error)") }
        let before = (store.notebooks.count, store.folders.count)
        do { _ = try await moodle.bring(broken, broken.files, store); check(false, "a file that isn't there came") } catch { say("not there: \(error.localizedDescription)") }
        check(before == (store.notebooks.count, store.folders.count) && moodle.bringing == nil, "something is left of it")

        // A Jupyter notebook is JSON, just like a no from Moodle.
        do {
            let (book, made) = try await moodle.bring(moodle.homework(26)!, moodle.homework(26)!.files, store)
            say("jupyter: \(store[book]?.pages.count ?? 0) pages, beside it \(store.documents(in: made.folder).map(\.name))")
            check((store[book]?.pages.count ?? 0) == 5 && store[book]?.papers.count == 1 && made.lost.isEmpty && store.documents(in: made.folder).contains { $0.name == "assignment_4.ipynb" }, "the Jupyter notebook didn't become pages")
            for page in store[book]?.pages.prefix(3) ?? [] { if let drawn = Papers.page(book, store[book]?.print(page)) { shots.append(("jupyter", Papers.image(drawn, CGSize(width: 595, height: 842)))) } }
            let (some, part) = try await moodle.bring(moodle.homework(27)!, moodle.homework(27)!.files, store)
            check(store[some]?.pages.count == 1 && part.lost == ["gone.pdf"], "one missing: \(store[some]?.pages.count ?? 0) pages, lost \(part.lost)")
            let (odd, rest) = try await moodle.bring(moodle.homework(28)!, moodle.homework(28)!.files, store)
            check(store[odd] != nil && rest.lost.isEmpty && store.documents(in: rest.folder).contains { $0.name == "odd.ipynb" }, "what isn't really Jupyter is lost")
            // One with the web's own marks in it.
            let web = FileManager.default.temporaryDirectory.appending(path: "web.ipynb")
            try WebJupyter.file.write(to: web, atomically: true, encoding: .utf8)
            let sheets = await Typeset.jupyter(web), said = sheets?.string ?? ""
            say("with marks of the web: \(sheets?.pageCount ?? 0) pages, \(said.count) letters")
            check((3...5).contains(sheets?.pageCount ?? 0) && said.contains("dictionaries and recursion"), "with marks of the web it didn't become pages")
            for left in ["<img", "<b>", "<code>", "</", "&nbsp;", "**", "attachment:", "<style", "alert("] where said.replacingOccurrences(of: "<div>not a tag</div>", with: "").contains(left) { check(false, "“\(left)” is left of the web's marks") }
            for page in 0..<(sheets?.pageCount ?? 0) { shots.append(("marks of the web", Papers.image(Papers.Leaf(sheets!.page(at: page)!.pageRef!), CGSize(width: 595, height: 842)))) }
        } catch { check(false, "Jupyter failed: \(error)") }

        // The AI.
        var done: [Deed] = []
        var shelf = Shelf(store: store, cloud: cloud, reading: reading, id: nil)
        shelf.did = { done.append($0) }
        let list = await shelf.act("courses", [:]) { _ in }
        say("courses: " + list.replacingOccurrences(of: "\n", with: " / "))
        check(list.contains("1: אלגוריתמים / Algorithms") && !list.contains("Old course") && list.contains("“Broken”") && !list.contains("secret"), "the list is wrong")
        let inside = await shelf.act("courses", ["course": 1]) { _ in }
        say("course 1: " + inside.replacingOccurrences(of: "\n", with: " / "))
        let tag = inside.components(separatedBy: "\n").first { $0.contains("syllabus.pdf") }.flatMap { $0.firstMatch(of: /\[(m\w+)\]/).map { String($0.1) } } ?? "?"
        let all = (store.notebooks.count, store.documents.count, store.folders.count)
        // Only read, for an exam.
        let words = await shelf.act("courses", ["file": tag]) { _ in }
        say("only read: " + words.replacingOccurrences(of: "\n", with: " / "))
        check(words.contains("syllabus.pdf, page 1") && all == (store.notebooks.count, store.documents.count, store.folders.count), "the syllabus can't be read, or it stays")
        let came = await shelf.act("fetch", ["files": [tag], "name": "Syllabus"]) { _ in }
        say("fetch: \(came.replacingOccurrences(of: "\n", with: " / "))")
        check(store.notebooks.count == all.0 + 1 && store.notebooks.contains { $0.name == "Syllabus" && store.pathName($0.folder) == "Algo" }, "the syllabus isn't there")
        done.last?.back?()
        check(all == (store.notebooks.count, store.documents.count, store.folders.count), "it wasn't taken back")
        say("as a file, elsewhere: " + (await shelf.act("fetch", ["files": [tag], "as": "files", "folder": ["Exams", "Moed A"]]) { _ in }).replacingOccurrences(of: "\n", with: " / "))
        check(store.documents.contains { $0.name == "syllabus.pdf" && store.pathName($0.folder) == "Exams › Moed A" }, "the file isn't there")
        done.last?.back?()
        check(all == (store.notebooks.count, store.documents.count, store.folders.count), "the file wasn't taken back with its folders")
        for input in [["files": ["m00000000"]], ["homework": 999], [:], ["homework": 11], ["homework": 24]] as [[String: Any]] { say("fetch \(input): " + (await shelf.act("fetch", input) { _ in }).replacingOccurrences(of: "\n", with: " / ")) }

        store.delete(.notebook(moodle.notebook(moodle.homework(27)!, store)!))
        let partly = await shelf.act("fetch", ["homework": 27]) { _ in }
        check(partly.contains("didn't give: gone.pdf"), "the AI doesn't hear what is missing: \(partly)")
        if let file = store.documents.first(where: { $0.name == "assignment_4.ipynb" }) {
            let read = (await shelf.look("read", ["item": shelf.tags.tag(.document(file.id))])).compactMap { $0["text"] as? String }.joined()
            say("read: " + read.prefix(300).replacingOccurrences(of: "\n", with: " / "))
            check(read.contains("squares"), "the AI can't read the Jupyter notebook")
        }

        // Hidden, and the sign-in that ends.
        moodle.hide(undated)
        check(!moodle.open.contains(undated) && moodle.hides, "it isn't hidden")
        await shot("settings, signed in", NavigationStack { MoodlePage() }, CGSize(width: 600, height: 400))
        Campus.valid = false
        await moodle.look(now: true)
        check(moodle.ended && moodle.signed && !moodle.open.isEmpty, "an ended sign-in isn't noticed")
        await shot("the sign-in has ended", NavigationStack { FolderView(id: nil, path: .constant([])) })
        check(Campus.strangers.isEmpty, "the sign-in went to \(Campus.strangers)")
        moodle.signOut()
        check(moodle.open.isEmpty && !moodle.signed && !Shelf.hands.contains { $0["name"] as? String == "courses" }, "something is left after signing out")
        // As it is for everybody else: nothing of it, and no gap where it would be.
        await shot("the main page, not signed in", NavigationStack { FolderView(id: nil, path: .constant([])) })
        say("moodle: \(wrong) things wrong")
    }
}

private struct PlainBubbleCheck: View {
    let inside: Bool
    @State private var open = false
    var body: some View {
        Group { if inside { Leaves(move: { _, _ in }) { ForEach([1, 2], id: \.self) { one in if one == 1 { text.containerValue(\.homework, 1) } else { Text(verbatim: "other").containerValue(\.homework, 2) } } } } else { text } }
            .task { try? await Task.sleep(for: .seconds(0.3)); open = true; try? await Task.sleep(for: .seconds(1.5)); open = false }
    }
    private var text: some View {
        Text(verbatim: "plain").popover(isPresented: $open) { Text(verbatim: "window").padding().presentationCompactAdaptation(.popover) }
    }
}

private struct HWPlain: View {
    @State private var open = false
    var body: some View {
        Text(verbatim: "plain").popover(isPresented: $open) { Text(verbatim: "window").padding().presentationCompactAdaptation(.popover) }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("HW"))) { open = $0.object != nil }
    }
}
