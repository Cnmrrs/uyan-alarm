import Foundation

/// Tek bir uyanma sorusu. Cevaplar her zaman negatif olmayan tam sayıdır (tuş takımında eksi yok).
struct Challenge: Identifiable, Equatable {
    let id = UUID()
    let prompt: String
    let answer: Int
}

enum ChallengeGenerator {
    static func make(_ difficulty: Difficulty) -> Challenge {
        switch difficulty {
        case .easy: return pick([add2, sub2, mulSmall])
        case .medium: return pick([mulTeen, add3, mulPlus, arithSeq, sub3])
        case .hard: return pick([mulTwoDigit, mulMinus, square, geoSeq, sumTimes, division])
        case .brutal: return pick([bigMix, sumSquares, tripleMul, fibSeq, bigDivision, mulTwoDigit])
        }
    }

    /// Bir öncekiyle aynı soruyu üretmemeye çalışır.
    static func make(_ difficulty: Difficulty, avoiding previous: Challenge?) -> Challenge {
        var next = make(difficulty)
        var tries = 0
        while next.prompt == previous?.prompt && tries < 5 { next = make(difficulty); tries += 1 }
        return next
    }

    private static func pick(_ makers: [() -> Challenge]) -> Challenge {
        makers.randomElement()!()
    }

    private static func r(_ range: ClosedRange<Int>) -> Int { Int.random(in: range) }

    // MARK: Kolay
    private static func add2() -> Challenge {
        let a = r(12...69), b = r(11...49)
        return Challenge(prompt: "\(a) + \(b)", answer: a + b)
    }
    private static func sub2() -> Challenge {
        let a = r(40...99), b = r(11...(a - 5))
        return Challenge(prompt: "\(a) − \(b)", answer: a - b)
    }
    private static func mulSmall() -> Challenge {
        let a = r(3...9), b = r(3...9)
        return Challenge(prompt: "\(a) × \(b)", answer: a * b)
    }

    // MARK: Orta
    private static func mulTeen() -> Challenge {
        let a = r(12...19), b = r(3...9)
        return Challenge(prompt: "\(a) × \(b)", answer: a * b)
    }
    private static func add3() -> Challenge {
        let a = r(15...89), b = r(15...89), c = r(15...89)
        return Challenge(prompt: "\(a) + \(b) + \(c)", answer: a + b + c)
    }
    private static func mulPlus() -> Challenge {
        let a = r(4...9), b = r(6...12), c = r(11...59)
        return Challenge(prompt: "\(a) × \(b) + \(c)", answer: a * b + c)
    }
    private static func arithSeq() -> Challenge {
        let start = r(2...30), step = r(3...13)
        let items = (0..<4).map { start + $0 * step }
        return Challenge(prompt: items.map(String.init).joined(separator: ", ") + ", ?", answer: start + 4 * step)
    }
    private static func sub3() -> Challenge {
        let a = r(200...999), b = r(25...199)
        return Challenge(prompt: "\(a) − \(b)", answer: a - b)
    }

    // MARK: Zor
    private static func mulTwoDigit() -> Challenge {
        let a = r(12...39), b = r(12...29)
        return Challenge(prompt: "\(a) × \(b)", answer: a * b)
    }
    private static func mulMinus() -> Challenge {
        let a = r(7...19), b = r(7...15), c = r(10...(a * b - 1))
        return Challenge(prompt: "\(a) × \(b) − \(c)", answer: a * b - c)
    }
    private static func square() -> Challenge {
        let n = r(11...29)
        return Challenge(prompt: "\(n)²", answer: n * n)
    }
    private static func geoSeq() -> Challenge {
        let start = r(2...7), ratio = r(2...4)
        let items = (0..<4).map { start * Int(pow(Double(ratio), Double($0))) }
        return Challenge(prompt: items.map(String.init).joined(separator: ", ") + ", ?",
                         answer: start * Int(pow(Double(ratio), 4)))
    }
    private static func sumTimes() -> Challenge {
        let a = r(11...35), b = r(11...35), c = r(3...9)
        return Challenge(prompt: "(\(a) + \(b)) × \(c)", answer: (a + b) * c)
    }
    private static func division() -> Challenge {
        let b = r(6...19), q = r(7...29)
        return Challenge(prompt: "\(b * q) ÷ \(b)", answer: q)
    }

    // MARK: Acımasız
    private static func bigMix() -> Challenge {
        let a = r(101...399), b = r(3...9), c = r(11...29), d = r(11...19)
        return Challenge(prompt: "\(a) × \(b) + \(c) × \(d)", answer: a * b + c * d)
    }
    private static func sumSquares() -> Challenge {
        let a = r(11...25), b = r(11...25)
        return Challenge(prompt: "\(a)² + \(b)²", answer: a * a + b * b)
    }
    private static func tripleMul() -> Challenge {
        let a = r(4...13), b = r(4...13), c = r(4...13)
        return Challenge(prompt: "\(a) × \(b) × \(c)", answer: a * b * c)
    }
    private static func fibSeq() -> Challenge {
        var x = r(1...9)
        var y = r(x...(x + 9))
        var items = [x, y]
        for _ in 0..<4 { (x, y) = (y, x + y); items.append(y) }
        let answer = items.removeLast()
        return Challenge(prompt: items.map(String.init).joined(separator: ", ") + ", ?", answer: answer)
    }
    private static func bigDivision() -> Challenge {
        let b = r(13...49), q = r(21...99)
        return Challenge(prompt: "\(b * q) ÷ \(b)", answer: q)
    }
}
