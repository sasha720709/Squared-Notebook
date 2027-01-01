import UIKit

extension Try {
    /// Words of an AI for a place where no formula can be set: what stands there in the end?
    func plain() {
        let all: [(String, String)] = [
            ("The sign is wrong here", "The sign is wrong here"),
            ("Should be $-x$, not $x$", "Should be -x, not x"),
            (#"Use $\frac{d}{dx} e^{-x} = -e^{-x}$"#, "Use d/dx e⁻ˣ = -e⁻ˣ"),
            ("It is $x^2/2$", "It is x²/2"),
            (#"$\frac{x^2+1}{2}$ and not $\frac12$"#, "(x²+1)/2 and not 1/2"),
            ("**Sign:** this is a `minus`", "Sign: this is a minus"),
            (#"$\sqrt{2}$ is irrational"#, "√2 is irrational"),
            (#"Runs in $O(n \log n)$"#, "Runs in O(n log n)"),
            (#"Forgotten: $\int_0^1 x\,dx$"#, "Forgotten: ∫₀¹ x dx"),
            (#"\(\alpha + \beta\) is missing"#, "α + β is missing"),
            (#"Because $a_{n+1} \le a_n$"#, "Because aₙ₊₁ ≤ aₙ"),
            ("It costs $5, and not $7", "It costs $5, and not $7"),
            (#"\$5 more"#, "$5 more"),
            (#"All of $\mathbb{R}^2$"#, "All of ℝ²"),
            (#"An angle of $90^\circ$"#, "An angle of 90°"),
            (#"$\text{rank}(A) = 2$"#, "rank(A) = 2"),
            (#"$x \in \{1, 2\}$"#, "x ∈ {1, 2}"),
            (#"$50\%$ of it"#, "50% of it"),
            (#"Write \frac{1}{2} here"#, "Write 1/2 here"),
            (#"$\lim_{x \to 0} \frac{\sin x}{x} = 1$"#, "lim_(x → 0) (sin x)/x = 1"),
            ("2*3 is 6, and snake_case stays", "2*3 is 6, and snake_case stays"),
            ("כאן צריך $x^2$ ולא $x$", "כאן צריך x² ולא x"),
            (#"Не $\ge$, а $\le$"#, "Не ≥, а ≤"),
            ("A lone $ and a lone \\ stay", "A lone $ and a lone \\ stay"),
            (#"$\left(\frac{a}{b}\right)^n$"#, "(a/b)ⁿ"),
            (#"$a \equiv b \pmod{n}$"#, "a ≡ b (mod n)"),
            (#"$\overrightarrow{AB}$ and $\cos^2\theta$"#, "AB and cos²θ"),
            (#"$\log{n}$ and $\sin{2x}$"#, "log n and sin 2x"),
            ("Greedy algorithms", "Greedy algorithms"),
            ("Use n**2 and 2**n, not n*2", "Use n**2 and 2**n, not n*2"),
            ("(n+1)**2 is **not** x[i]**3", "(n+1)**2 is not x[i]**3"),
            ("By (*) and (**), *not* by (*)", "By (*) and (**), not by (*)"),
            (#"Print `\n` and `a_b` with `f"$x"`"#, #"Print \n and a_b with f"$x""#),
            (#"Ends with \n, or C:\Users\me"#, #"Ends with \n, or C:\Users\me"#),
            (#"my_list \le 5 and x_1 \ge y^2"#, "my_list ≤ 5 and x₁ ≥ y²"),
            (#"f(*args) and g(**kwargs), or f(*args)"#, "f(*args) and g(**kwargs), or f(*args)"),
            (#"The group $(G, *)$, and $*$ is $*$"#, "The group (G, *), and * is *"),
            (#"$x^*$ and $y^*$ are best"#, "x* and y* are best"),
            (#"$\frac{-b \pm \sqrt{b^2-4ac}}{2a}$"#, "(-b ± √(b²-4ac))/(2a)"),
            (#"$\bar{x}$, $\hat p$ and $\vec{v}$"#, "x̄, p̂ and v⃗"),
            (#"$\binom{n}{k} \quad \forall n \in \N$"#, "C(n, k) ∀ n ∈ ℕ"),
            (#"$A = \begin{pmatrix} 1 & 2 \\ 3 & 4 \end{pmatrix}$"#, "A = (1 2; 3 4)"),
            (#"$\|x\| \le 1$ and $|x|_1$"#, "‖x‖ ≤ 1 and |x|₁"),
            (#"50\% of snake\_case"#, "50% of snake_case"),
            ("ה**סימן** שגוי, ו-*לא* ה-x**2", "הסימן שגוי, ו-לא ה-x**2"),
            ("***Both*** and **this *too***", "Both and this too"),
            (#"(a+b)^2 \ne a^2 + b^2"#, "(a+b)² ≠ a² + b²"),
            ("2 ** 3 and 2 * 3 * 4", "2 ** 3 and 2 * 3 * 4"),
            (#"$\lambda_max$ of $my_list$, $\alpha_i b_j$"#, "λ_max of my_list, αᵢ bⱼ"),
        ]
        var wrong = 0
        for (from, to) in all where Plain.words(from) != to {
            wrong += 1
            say("WRONG “\(from)” became “\(Plain.words(from))” and not “\(to)”")
        }
        let begun = CACurrentMediaTime()
        for (from, _) in all { _ = Plain.words(from) }
        say("plain: \(wrong) things wrong in \(all.count), \(String(format: "%.1f", (CACurrentMediaTime() - begun) * 1000)) ms for all")
        against(all.map(\.0))
    }

    /// The version before is in plain-before.swift: put together at random, both have to say the same.
    private func against(_ texts: [String]) {
        var seed: UInt64 = 7
        func next(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int(seed >> 33) % n }
        let bits = texts.flatMap { text -> [String] in
            let signs = Array(text); guard signs.count > 6 else { return [text] }
            return [text, String(signs[..<(signs.count / 2)]), String(signs[(signs.count / 2)...]), String(signs[(signs.count / 3)..<(2 * signs.count / 3)])]
        } + ["$", "\\", "{", "}", "_", "^", "&", "*", "**", "`", " ", "  ", "\\begin{pmatrix}", "\\end{pmatrix}", "\\\\", "\\_", "\\{", "\\}", "\\,", "\n", "ab_cd", "x_1", "\\alpha"]
        var apart = 0, before = 0.0, now = 0.0
        for _ in 0..<1500 {
            let text = (0...next(4)).map { _ in bits[next(bits.count)] }.joined()
            let one = CACurrentMediaTime(), old = PlainBefore.words(text), two = CACurrentMediaTime(), new = Plain.words(text)
            before += two - one; now += CACurrentMediaTime() - two
            guard old != new else { continue }
            apart += 1
            if apart < 8 { say("NOT THE SAME “\(text)”: before “\(old)”, now “\(new)”") }
        }
        say("plain: \(apart) of 1500 not as before, \(String(format: "%.0f", before * 1000)) ms before, \(String(format: "%.0f", now * 1000)) ms now")
    }
}
