import Foundation

/// An AI's words for a place where no formula can be set: a remark on the page, or the name of a note. Some put LaTeX and
/// bold signs there, whatever they are told. It becomes what one would write by hand: x²/2 and not \frac{x^2}{2}.
/// What is no LaTeX stays as it is: n**2, my_list, \n and (*).
enum Plain {
    static func words(_ text: String) -> String {
        guard text.contains(where: { "$\\*`".contains($0) }) else { return text }
        // Code is put aside, and comes back without its marks.
        var code: [String] = []
        var set = text.replacing(/```|`([^`\n]+)`/) { found -> String in
            guard let inside = found.1 else { return "" }
            code.append(String(inside))
            return place(code.count)
        }
        set = unmarked(set).replacing(/\\\$|\$\$?((?:\\.|[^$\\])+?)\$\$?|\\\((.+?)\\\)|\\\[(.+?)\\\]/) { found -> String in
            guard let tex = found.1 ?? found.2 ?? found.3 else { return "$" }
            return money(tex) ? String(found.0) : formula(String(tex), alone: true)
        }
        // Some forget the dollar signs.
        set = meant(set) ? formula(set, alone: false) : set.replacing(/\\([%&#_])/) { String($0.1) }
        for (index, one) in code.enumerated() { set = set.replacing(place(index + 1), with: one) }
        return tidy(set.replacing("\u{E003}", with: "**"))
    }

    private static func place(_ index: Int) -> String { String(UnicodeScalar(UInt32(0xE100 + min(index, 5000)))!) }

    /// Without the stars that make words bold or let them lean. A power and a (*) keep theirs.
    private static func unmarked(_ text: String) -> String {
        guard text.contains("*") else { return text }
        var text = text.replacing(/(\d)\*\*(?=[A-Za-z\d(])|([)\]])\*\*(?=\d)|([A-Za-z_])\*\*(?=\d)/) { found -> String in
            String(found.1 ?? found.2 ?? found.3 ?? "") + "\u{E003}"
        }
        for _ in 0..<2 {
            text = text.replacing(/(^|[^A-Za-z0-9_À-ԯ)\]*\\^$])\*([^\s*)\]}](?:[^*\n]*[^\s*(\[{])?)\*(?![A-Za-z0-9_À-ԯ]|\*(?!\*(?!\*)))/) { found -> String in String(found.1) + String(found.2) }
            text = text.replacing(/\*\*([^\s*)\]}](?:[^*\n]*[^\s*(\[{])?)\*\*/) { String($0.1) }
        }
        return text
    }

    /// Between two prices stands no formula: "$5, and not $7".
    private static func money(_ text: Substring) -> Bool {
        text.last?.isWhitespace == true && text.prefixMatch(of: /\d[\d.,]*(?![\w\\^_(=+*<>])/) != nil && text.contains(/\p{L}{2}/) && !text.contains(/[\\=+*<>^_]/)
    }

    /// Whether a sign of LaTeX stands in there. In "C:\Users" and "\n" nobody means one.
    private static func meant(_ text: String) -> Bool {
        text.matches(of: /\\([a-zA-Z]{2,})/).contains { signs[String($0.1)] != nil || others.contains(String($0.1)) }
    }

    private static func tidy(_ text: String) -> String {
        (text.contains("  ") ? text.replacing(/[^\S\n]{2,}/, with: " ") : text).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// `alone` is what stood between dollar signs. Otherwise it is a whole sentence with a formula somewhere in it.
    /// Looking for a pattern takes long, so it is only done where its first sign is there at all.
    private static func formula(_ tex: String, alone: Bool) -> String {
        guard tex.contains(where: { "\\^_{}&".contains($0) }) else { return tidy(tex) }
        var text = tex
        if text.contains("\\begin") || text.contains("\\end") {
            text = text.replacing(/\\begin\{[bBpvV]?matrix\}(.*?)\\end\{[bBpvV]?matrix\}/) { found -> String in
                let rows = String(found.1).replacing(/\s*\\\\\s*/, with: "; ").replacing("&", with: " ").trimmingCharacters(in: .whitespaces)
                return "(" + rows + ")"
            }
            text = text.replacing(/\\(?:begin|end)\{[a-zA-Z]+\*?\}/, with: " ")
        }
        if alone, text.contains("&") { text = text.replacing(/(^|[^\\])&/) { found -> String in String(found.1) + " " } }
        // Words with a line between them are a name.
        if text.contains("_") { text = text.replacing(/([A-Za-z]{2,})_(?=[A-Za-z]{2,})/) { String($0.1) + "\u{E002}" } }
        if text.contains("\\") { text = signed(text) }
        for _ in 0..<8 {
            guard text.contains("{") || text.contains("\\") else { break }
            let before = text
            if text.contains("\\") { text = built(text) }
            text = text.replacing(/([\^_])\s*\{([^{}]*)\}/) { small($0.1 == "^", $0.2) }
            if text == before { break }
        }
        text = text.replacing("^∘", with: "°").replacing("^′", with: "′")
        if alone {
            text = text.replacing(/([\^_])\s*([\p{L}\d+\-*∞])/) { small($0.1 == "^", $0.2) }
        } else {
            // Only with one letter before it and one behind it: my_list is no formula.
            text = text.replacing(/((?:^|[^A-Za-z0-9_])\p{L}|[)\]|])([\^_])([\p{L}\d+\-*∞])(?![\p{L}\d_])/) { found -> String in String(found.1) + small(found.2 == "^", found.3) }
        }
        if text.contains("\\") { text = bare(text, alone) }
        text = text.filter { $0 != "{" && $0 != "}" }
        return tidy(text.replacing("\u{E000}", with: "{").replacing("\u{E001}", with: "}").replacing("\u{E002}", with: "_"))
    }

    /// The signs that have a letter of their own. What is meant as it stands there is put aside, so that nothing takes it for LaTeX.
    private static func signed(_ tex: String) -> String {
        var text = tex.replacing("\\\\", with: " ").replacing("\\{", with: "\u{E000}").replacing("\\}", with: "\u{E001}").replacing("\\_", with: "\u{E002}")
        text = text.replacing(/\\([%&#$])/) { String($0.1) }.replacing(/\\[,;: ]|\\q?quad(?![a-zA-Z])/, with: " ").replacing("\\!", with: "").replacing("\\|", with: "‖")
        text = text.replacing(/\\(?:left|right|[bB]igg?[lr]?|displaystyle|limits|nolimits)(?![a-zA-Z])\s*/, with: "")
        text = text.replacing(/\\([a-zA-Z]+)/) { signs[String($0.1)] ?? String($0.0) }
        return text.replacing(/\\(hat|widehat|bar|overline|vec|tilde|widetilde|dot)\s*(?:\{(\p{L})\}|(\p{L})(?!\p{L}))/) { found -> String in
            String(found.2 ?? found.3 ?? "") + (above[String(found.1)] ?? "")
        }
    }

    /// What is made of parts, from the inside out.
    private static func built(_ tex: String) -> String {
        var text = tex.replacing(/\\mathbb\s*(?:\{([A-Z])\}|([A-Z]))/) { found -> String in
            let letter = String(found.1 ?? found.2 ?? "")
            return double[letter] ?? letter
        }
        text = text.replacing(/\\[dtc]?frac\s*(?:\{([^{}]*)\}|(\w))\s*(?:\{([^{}]*)\}|(\w))/) { found -> String in
            let below = bound(found.3 ?? found.4 ?? "")
            return bound(found.1 ?? found.2 ?? "") + "/" + (below.contains(/^\d+\p{L}/) ? "(" + below + ")" : below)
        }
        text = text.replacing(/\\[dt]?binom\s*\{([^{}]*)\}\s*\{([^{}]*)\}/) { found -> String in "C(" + String(found.1) + ", " + String(found.2) + ")" }
        text = text.replacing(/\\sqrt\s*(?:\{([^{}]*)\}|(\w))/) { found -> String in "√" + bound(found.1 ?? found.2 ?? "") }
        return text.replacing(/\\(?:text[a-z]*|math[a-z]+|emph|operatorname\*?|boldsymbol|overline|underline|wide[a-z]+|hat|bar|vec|tilde|dot|mbox|boxed)\s*\{([^{}]*)\}/) { String($0.1) }
    }

    /// The rest without its backslash.
    private static func bare(_ tex: String, _ alone: Bool) -> String {
        var text = tex.replacing(/\\((?:arc)?(?:sin|cos|tan|cot)h?|log|ln|lg|exp|max|min|sup|inf|lim|det|dim|ker|deg|gcd)\s*\{([^{}]*)\}/) { found -> String in String(found.1) + " " + String(found.2) }
        text = text.replacing(/\\pmod\s*\{([^{}]*)\}/) { found -> String in "(mod " + String(found.1) + ")" }
        text = text.replacing(/\\[a-zA-Z]{2,}\s*\{([^{}]*)\}/) { String($0.1) }
        return text.replacing(/\\([a-zA-Z]+)/) { found -> String in
            let name = String(found.1)
            if name.count > 1 { return name }
            return alone ? double[name] ?? name : String(found.0)
        }
    }

    /// As one thing, where a bar or a root held it together.
    private static func bound(_ text: Substring) -> String {
        let inside = text.trimmingCharacters(in: .whitespaces)
        return inside.contains(where: { " +-−·×/=±,".contains($0) }) ? "(" + inside + ")" : inside
    }

    /// Small and up or down, if there are such letters.
    private static func small(_ up: Bool, _ text: Substring) -> String {
        let letters = text.filter { !$0.isWhitespace }, known = letters.compactMap { (up ? raised : lowered)[$0] }
        if known.count == letters.count { return String(known) }
        return (up ? "^" : "_") + (text.count == 1 ? String(text) : "(" + String(text) + ")")
    }

    private static func pairs(_ text: String) -> [String: String] {
        let all = text.split(whereSeparator: \.isWhitespace).map(String.init)
        return Dictionary(stride(from: 0, to: all.count - 1, by: 2).map { (all[$0], all[$0 + 1]) }, uniquingKeysWith: { $1 })
    }
    private static func letters(_ from: String, _ to: String) -> [Character: Character] { Dictionary(zip(from, to), uniquingKeysWith: { $1 }) }

    private static let raised = letters("0123456789+-−=()nixyabcdefghjklmoprstuvwzT*", "⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻⁻⁼⁽⁾ⁿⁱˣʸᵃᵇᶜᵈᵉᶠᵍʰʲᵏˡᵐᵒᵖʳˢᵗᵘᵛʷᶻᵀ*")
    private static let lowered = letters("0123456789+-−=()aehijklmnoprstuvx", "₀₁₂₃₄₅₆₇₈₉₊₋₋₌₍₎ₐₑₕᵢⱼₖₗₘₙₒₚᵣₛₜᵤᵥₓ")
    private static let double = pairs("R ℝ N ℕ Z ℤ Q ℚ C ℂ P ℙ")
    /// A letter with a mark above it.
    private static let above = ["hat": "\u{302}", "widehat": "\u{302}", "bar": "\u{304}", "overline": "\u{304}", "vec": "\u{20D7}", "tilde": "\u{303}", "widetilde": "\u{303}", "dot": "\u{307}"]
    private static let signs = pairs("""
        cdot · times × div ÷ pm ± mp ∓ le ≤ leq ≤ leqslant ≤ ge ≥ geq ≥ geqslant ≥ ne ≠ neq ≠ approx ≈ equiv ≡ sim ~ cong ≅ propto ∝ ll ≪ gg ≫
        to → rightarrow → longrightarrow → leftarrow ← Rightarrow ⇒ implies ⇒ Longrightarrow ⇒ Leftarrow ⇐ iff ⇔ Leftrightarrow ⇔ leftrightarrow ↔ mapsto ↦
        infty ∞ in ∈ notin ∉ ni ∋ subset ⊂ subseteq ⊆ supset ⊃ supseteq ⊇ cup ∪ cap ∩ setminus ∖ emptyset ∅ varnothing ∅ forall ∀ exists ∃ neg ¬ lnot ¬
        land ∧ wedge ∧ lor ∨ vee ∨ oplus ⊕ otimes ⊗ int ∫ iint ∬ oint ∮ sum ∑ prod ∏ partial ∂ nabla ∇ circ ∘ angle ∠ perp ⊥ parallel ∥ mid | vert | lvert | rvert |
        lfloor ⌊ rfloor ⌋ lceil ⌈ rceil ⌉ langle ⟨ rangle ⟩ dots … ldots … cdots … prime ′ degree ° ell ℓ hbar ħ ast * star ⋆ bullet •
        alpha α beta β gamma γ delta δ epsilon ε varepsilon ε zeta ζ eta η theta θ vartheta θ iota ι kappa κ lambda λ mu μ nu ν xi ξ pi π rho ρ sigma σ tau τ
        upsilon υ phi φ varphi φ chi χ psi ψ omega ω Gamma Γ Delta Δ Theta Θ Lambda Λ Xi Ξ Pi Π Sigma Σ Phi Φ Psi Ψ Omega Ω
        """)
    /// What is understood besides the signs.
    private static let others = Set("""
        frac dfrac tfrac cfrac sqrt binom dbinom tbinom left right big Big bigg Bigg text textbf textit texttt textrm emph mathbb mathbf mathrm mathcal mathit mathsf operatorname
        boldsymbol overline underline widehat widetilde hat bar vec tilde dot mbox boxed sin cos tan cot arcsin arccos arctan sinh cosh tanh log ln lg exp max min sup inf lim det
        dim ker deg gcd pmod bmod mod quad qquad begin end
        """.split(whereSeparator: \.isWhitespace).map(String.init))
}
