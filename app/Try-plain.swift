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
        ]
        var wrong = 0
        for (from, to) in all where Plain.words(from) != to {
            wrong += 1
            say("WRONG “\(from)” became “\(Plain.words(from))” and not “\(to)”")
        }
        let begun = CACurrentMediaTime()
        for (from, _) in all { _ = Plain.words(from) }
        say("plain: \(wrong) things wrong in \(all.count), \(String(format: "%.1f", (CACurrentMediaTime() - begun) * 1000)) ms for all")
    }
}
