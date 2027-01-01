import Foundation

/// An AI's words for a place where no formula can be set: a remark on the page, or the name of a note. Some put LaTeX and
/// bold signs there, whatever they are told. It becomes what one would write by hand: x²/2 and not \frac{x^2}{2}.
enum Plain {
    static func words(_ text: String) -> String {
        guard text.contains(where: { "$\\*`".contains($0) }) else { return text }
        let bare = text.replacing("**", with: "").replacing("`", with: "")
        let set = bare.replacing(/\\\$|\$\$?((?:\\.|[^$\\])+?)\$\$?|\\\((.+?)\\\)|\\\[(.+?)\\\]/) { found -> String in
            guard let tex = found.1 ?? found.2 ?? found.3 else { return "$" }
            return money(tex) ? String(found.0) : formula(String(tex))
        }
        // Some forget the dollar signs.
        return tidy(set.contains(/\\[a-zA-Z]/) ? formula(set) : set)
    }

    /// Between two prices stands no formula: "$5, and not $7".
    private static func money(_ text: Substring) -> Bool {
        text.last?.isWhitespace == true && text.prefixMatch(of: /\d[\d.,]*(?![\w\\^_(=+*<>])/) != nil && text.contains(/\p{L}{2}/) && !text.contains(/[\\=+*<>^_]/)
    }

    private static func tidy(_ text: String) -> String { text.replacing(/[^\S\n]{2,}/, with: " ").trimmingCharacters(in: .whitespacesAndNewlines) }

    private static func formula(_ tex: String) -> String {
        // What is meant as it stands there is put aside, so that nothing below takes it for a sign of LaTeX.
        var text = tex.replacing("\\\\", with: " ").replacing("\\{", with: "\u{E000}").replacing("\\}", with: "\u{E001}").replacing("\\_", with: "\u{E002}")
        text = text.replacing(/\\([%&#$])/) { String($0.1) }.replacing(/\\[,;: ]/, with: " ").replacing("\\!", with: "")
        text = text.replacing(/\\(?:left|right|[bB]igg?[lr]?|displaystyle|limits|nolimits)(?![a-zA-Z])\s*/, with: "")
        text = text.replacing(/\\([a-zA-Z]+)/) { signs[String($0.1)] ?? String($0.0) }
        for _ in 0..<8 {
            let before = text
            text = text.replacing(/\\mathbb\s*(?:\{([A-Z])\}|([A-Z]))/) { double[String($0.1 ?? $0.2 ?? "")] ?? String($0.1 ?? $0.2 ?? "") }
            text = text.replacing(/\\[dtc]?frac\s*(?:\{([^{}]*)\}|(\w))\s*(?:\{([^{}]*)\}|(\w))/) { bound($0.1 ?? $0.2 ?? "") + "/" + bound($0.3 ?? $0.4 ?? "") }
            text = text.replacing(/\\sqrt\s*(?:\{([^{}]*)\}|(\w))/) { "√" + bound($0.1 ?? $0.2 ?? "") }
            text = text.replacing(/\\(?:text[a-z]*|math[a-z]+|operatorname\*?|boldsymbol|overline|underline|widehat|hat|bar|vec|tilde|mbox|boxed)\s*\{([^{}]*)\}/) { String($0.1) }
            text = text.replacing(/([\^_])\s*\{([^{}]*)\}/) { small($0.1 == "^", $0.2) }
            if text == before { break }
        }
        text = text.replacing("^∘", with: "°").replacing("^′", with: "′")
        text = text.replacing(/([\^_])\s*([\p{L}\d+\-*∞])/) { small($0.1 == "^", $0.2) }
        text = text.replacing(/\\((?:arc)?(?:sin|cos|tan|cot)h?|log|ln|lg|exp|max|min|sup|inf|lim|det|dim|ker|deg|gcd)\s*\{([^{}]*)\}/) { String($0.1) + " " + String($0.2) }
        text = text.replacing(/\\pmod\s*\{([^{}]*)\}/) { "(mod " + String($0.1) + ")" }.replacing(/\\[a-zA-Z]+\s*\{([^{}]*)\}/) { String($0.1) }
        text = text.replacing(/\\([a-zA-Z]+)/) { String($0.1) }.replacing(/[{}]/, with: "")
        return tidy(text.replacing("\u{E000}", with: "{").replacing("\u{E001}", with: "}").replacing("\u{E002}", with: "_"))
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
    private static let signs = pairs("""
        cdot · times × div ÷ pm ± mp ∓ le ≤ leq ≤ leqslant ≤ ge ≥ geq ≥ geqslant ≥ ne ≠ neq ≠ approx ≈ equiv ≡ sim ~ cong ≅ propto ∝ ll ≪ gg ≫
        to → rightarrow → longrightarrow → leftarrow ← Rightarrow ⇒ implies ⇒ Longrightarrow ⇒ Leftarrow ⇐ iff ⇔ Leftrightarrow ⇔ leftrightarrow ↔ mapsto ↦
        infty ∞ in ∈ notin ∉ ni ∋ subset ⊂ subseteq ⊆ supset ⊃ supseteq ⊇ cup ∪ cap ∩ setminus ∖ emptyset ∅ varnothing ∅ forall ∀ exists ∃ neg ¬ lnot ¬
        land ∧ wedge ∧ lor ∨ vee ∨ oplus ⊕ otimes ⊗ int ∫ iint ∬ oint ∮ sum ∑ prod ∏ partial ∂ nabla ∇ circ ∘ angle ∠ perp ⊥ parallel ∥ mid | vert | lvert | rvert |
        lfloor ⌊ rfloor ⌋ lceil ⌈ rceil ⌉ langle ⟨ rangle ⟩ dots … ldots … cdots … prime ′ degree ° ell ℓ hbar ħ
        alpha α beta β gamma γ delta δ epsilon ε varepsilon ε zeta ζ eta η theta θ vartheta θ iota ι kappa κ lambda λ mu μ nu ν xi ξ pi π rho ρ sigma σ tau τ
        upsilon υ phi φ varphi φ chi χ psi ψ omega ω Gamma Γ Delta Δ Theta Θ Lambda Λ Xi Ξ Pi Π Sigma Σ Phi Φ Psi Ψ Omega Ω
        """)
}
