import Foundation

/// Soru türleri.
enum ChallengeKind: String, Codable, CaseIterable, Identifiable {
    case math, typing, memory, unscramble

    var id: String { rawValue }

    var title: String {
        switch self {
        case .math: return "Matematik"
        case .typing: return "Yazı yazma"
        case .memory: return "Hafıza"
        case .unscramble: return "Harf karıştırma"
        }
    }

    var detail: String {
        switch self {
        case .math: return "İşlemler ve sayı dizileri"
        case .typing: return "Gösterilen cümleyi aynen yaz"
        case .memory: return "Birkaç saniye görünen sayıyı hatırla"
        case .unscramble: return "Karışık harflerden kelimeyi bul"
        }
    }

    var symbol: String {
        switch self {
        case .math: return "function"
        case .typing: return "keyboard"
        case .memory: return "brain"
        case .unscramble: return "textformat.abc"
        }
    }

    /// Rakam tuş takımıyla cevaplanabilir mi (Apple Watch bunları kullanır).
    var isNumeric: Bool { self == .math || self == .memory }
}

/// Tek bir uyanma sorusu.
struct Challenge: Identifiable, Equatable {
    let id = UUID()
    let kind: ChallengeKind
    /// Sorunun üstünde görünen kısa talimat.
    let instruction: String
    let prompt: String
    let answer: String
    /// Hafıza sorusunda sayının görünür kalacağı süre.
    var revealSeconds: Double? = nil

    var usesNumberPad: Bool { kind.isNumeric }

    func check(_ input: String) -> Bool {
        Self.normalize(input) == Self.normalize(answer)
    }

    /// Büyük/küçük harf, noktalama ve fazla boşluk farkını yok sayar.
    static func normalize(_ text: String) -> String {
        let tr = Locale(identifier: "tr_TR")
        let lowered = text.lowercased(with: tr)
        let kept = lowered.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || $0 == " " }
        return String(String.UnicodeScalarView(kept))
            .split(separator: " ")
            .joined(separator: " ")
    }

    static func math(prompt: String, answer: Int) -> Challenge {
        Challenge(kind: .math, instruction: "Sonuç kaç?", prompt: prompt, answer: String(answer))
    }
}

enum ChallengeGenerator {
    /// Seçili türlerden rastgele bir soru üretir; bir öncekiyle aynı soruyu tekrarlamaz.
    static func make(kinds: Set<ChallengeKind>, difficulty: Difficulty, avoiding previous: Challenge? = nil) -> Challenge {
        let pool = kinds.isEmpty ? [ChallengeKind.math] : Array(kinds)
        var next = make(pool.randomElement()!, difficulty)
        var tries = 0
        while next.prompt == previous?.prompt && tries < 5 {
            next = make(pool.randomElement()!, difficulty)
            tries += 1
        }
        return next
    }

    static func make(_ kind: ChallengeKind, _ difficulty: Difficulty) -> Challenge {
        switch kind {
        case .math: return math(difficulty)
        case .typing: return typing(difficulty)
        case .memory: return memory(difficulty)
        case .unscramble: return unscramble(difficulty)
        }
    }

    // MARK: Yazı yazma

    private static let phrases: [Difficulty: [String]] = [
        .easy: [
            "Günaydın dünya", "Yataktan kalkıyorum", "Bugün güzel bir gün", "Uyandım ve hazırım",
            "Kahve zamanı geldi", "Gözlerim açık", "Erken kalkan yol alır", "Hadi kalk artık"
        ],
        .medium: [
            "Bugün kendime söz verdim ve yataktan kalkıyorum",
            "Sabahın erken saatleri günün en verimli zamanıdır",
            "Alarmı kapatmak için uyanık olmam gerekiyor",
            "Bir bardak su içip yüzümü yıkayacağım",
            "Ertelemek sadece sorunu ileriye atmaktır",
            "Güneş doğdu ve ben de onunla birlikte kalkıyorum"
        ],
        .hard: [
            "Disiplin, istediğin şey ile en çok istediğin şey arasında seçim yapmaktır",
            "Her sabah yeniden doğarız ve bugün yaptıklarımız en önemli olanıdır",
            "Beş dakika daha uyumak günün geri kalanını mahvetmeye değmez",
            "Başarı her gün tekrarlanan küçük çabaların toplamıdır",
            "Yatakta kalırsam hayallerimi sadece rüyamda görebilirim"
        ],
        .brutal: [
            "Şu an saat sabah ve ben bu uzun cümleyi hatasız yazarak uyanık olduğumu kanıtlıyorum",
            "Çekoslovakyalılaştıramadıklarımızdan mısınız diye sormadan önce kendi yatağından çık",
            "Şemsiyeci Şükrü şişeci Şaban'a şaşkın şaşkın şakalar şıklattı",
            "Bu sabah on yedi kere ertelemek yerine tek seferde kalkıp güne güçlü başlıyorum",
            "Uyku tatlıdır ama sorumluluklarım, hedeflerim ve kahvaltım çok daha tatlıdır"
        ]
    ]

    private static func typing(_ d: Difficulty) -> Challenge {
        let text = phrases[d]?.randomElement() ?? "Günaydın dünya"
        return Challenge(kind: .typing, instruction: "Bu cümleyi aynen yaz:", prompt: text, answer: text)
    }

    // MARK: Hafıza

    private static func memory(_ d: Difficulty) -> Challenge {
        let (count, seconds): (Int, Double) = {
            switch d {
            case .easy: return (4, 3)
            case .medium: return (6, 3.5)
            case .hard: return (8, 4)
            case .brutal: return (10, 4)
            }
        }()
        let digits = (0..<count).map { _ in String(Int.random(in: 0...9)) }.joined()
        let spaced = stride(from: 0, to: digits.count, by: 2).map { i -> String in
            let start = digits.index(digits.startIndex, offsetBy: i)
            let end = digits.index(start, offsetBy: min(2, digits.count - i))
            return String(digits[start..<end])
        }.joined(separator: " ")
        return Challenge(kind: .memory, instruction: "Bu sayıyı ezberle:", prompt: spaced, answer: digits,
                         revealSeconds: seconds)
    }

    // MARK: Harf karıştırma

    private static let words: [Difficulty: [String]] = [
        .easy: ["kalem", "masa", "elma", "kitap", "deniz", "güneş", "çiçek", "kahve", "ekmek", "bulut"],
        .medium: ["sabahlar", "pencere", "telefon", "kahvaltı", "battaniye", "bilgisayar", "otobüs", "mutfak"],
        .hard: ["uyanıklık", "alışkanlık", "sorumluluk", "kararlılık", "buzdolabı", "televizyon", "üniversite"],
        .brutal: ["disiplinsizlik", "mükemmeliyetçi", "sürdürülebilir", "kahvaltılık", "uykusuzluk", "gerçekleştirmek"]
    ]

    private static func unscramble(_ d: Difficulty) -> Challenge {
        let word = words[d]?.randomElement() ?? "kalem"
        let tr = Locale(identifier: "tr_TR")
        var letters = Array(word)
        repeat { letters.shuffle() } while String(letters) == word && word.count > 1
        let prompt = letters.map { String($0).uppercased(with: tr) }.joined(separator: " ")
        return Challenge(kind: .unscramble, instruction: "Harfleri düzenle, kelimeyi yaz:", prompt: prompt, answer: word)
    }

    // MARK: Matematik

    private static func math(_ difficulty: Difficulty) -> Challenge {
        switch difficulty {
        case .easy: return pick([add2, sub2, mulSmall])
        case .medium: return pick([mulTeen, add3, mulPlus, arithSeq, sub3])
        case .hard: return pick([mulTwoDigit, mulMinus, square, geoSeq, sumTimes, division])
        case .brutal: return pick([bigMix, sumSquares, tripleMul, fibSeq, bigDivision, mulTwoDigit])
        }
    }

    private static func pick(_ makers: [() -> Challenge]) -> Challenge {
        makers.randomElement()!()
    }

    private static func r(_ range: ClosedRange<Int>) -> Int { Int.random(in: range) }

    private static func add2() -> Challenge {
        let a = r(12...69), b = r(11...49)
        return .math(prompt: "\(a) + \(b)", answer: a + b)
    }
    private static func sub2() -> Challenge {
        let a = r(40...99), b = r(11...(a - 5))
        return .math(prompt: "\(a) − \(b)", answer: a - b)
    }
    private static func mulSmall() -> Challenge {
        let a = r(3...9), b = r(3...9)
        return .math(prompt: "\(a) × \(b)", answer: a * b)
    }
    private static func mulTeen() -> Challenge {
        let a = r(12...19), b = r(3...9)
        return .math(prompt: "\(a) × \(b)", answer: a * b)
    }
    private static func add3() -> Challenge {
        let a = r(15...89), b = r(15...89), c = r(15...89)
        return .math(prompt: "\(a) + \(b) + \(c)", answer: a + b + c)
    }
    private static func mulPlus() -> Challenge {
        let a = r(4...9), b = r(6...12), c = r(11...59)
        return .math(prompt: "\(a) × \(b) + \(c)", answer: a * b + c)
    }
    private static func arithSeq() -> Challenge {
        let start = r(2...30), step = r(3...13)
        let items = (0..<4).map { start + $0 * step }
        return .math(prompt: items.map(String.init).joined(separator: ", ") + ", ?", answer: start + 4 * step)
    }
    private static func sub3() -> Challenge {
        let a = r(200...999), b = r(25...199)
        return .math(prompt: "\(a) − \(b)", answer: a - b)
    }
    private static func mulTwoDigit() -> Challenge {
        let a = r(12...39), b = r(12...29)
        return .math(prompt: "\(a) × \(b)", answer: a * b)
    }
    private static func mulMinus() -> Challenge {
        let a = r(7...19), b = r(7...15), c = r(10...(a * b - 1))
        return .math(prompt: "\(a) × \(b) − \(c)", answer: a * b - c)
    }
    private static func square() -> Challenge {
        let n = r(11...29)
        return .math(prompt: "\(n)²", answer: n * n)
    }
    private static func geoSeq() -> Challenge {
        let start = r(2...7), ratio = r(2...4)
        let items = (0..<4).map { start * Int(pow(Double(ratio), Double($0))) }
        return .math(prompt: items.map(String.init).joined(separator: ", ") + ", ?",
                     answer: start * Int(pow(Double(ratio), 4)))
    }
    private static func sumTimes() -> Challenge {
        let a = r(11...35), b = r(11...35), c = r(3...9)
        return .math(prompt: "(\(a) + \(b)) × \(c)", answer: (a + b) * c)
    }
    private static func division() -> Challenge {
        let b = r(6...19), q = r(7...29)
        return .math(prompt: "\(b * q) ÷ \(b)", answer: q)
    }
    private static func bigMix() -> Challenge {
        let a = r(101...399), b = r(3...9), c = r(11...29), d = r(11...19)
        return .math(prompt: "\(a) × \(b) + \(c) × \(d)", answer: a * b + c * d)
    }
    private static func sumSquares() -> Challenge {
        let a = r(11...25), b = r(11...25)
        return .math(prompt: "\(a)² + \(b)²", answer: a * a + b * b)
    }
    private static func tripleMul() -> Challenge {
        let a = r(4...13), b = r(4...13), c = r(4...13)
        return .math(prompt: "\(a) × \(b) × \(c)", answer: a * b * c)
    }
    private static func fibSeq() -> Challenge {
        var x = r(1...9)
        var y = r(x...(x + 9))
        var items = [x, y]
        for _ in 0..<4 { (x, y) = (y, x + y); items.append(y) }
        let answer = items.removeLast()
        return .math(prompt: items.map(String.init).joined(separator: ", ") + ", ?", answer: answer)
    }
    private static func bigDivision() -> Challenge {
        let b = r(13...49), q = r(21...99)
        return .math(prompt: "\(b * q) ÷ \(b)", answer: q)
    }
}
