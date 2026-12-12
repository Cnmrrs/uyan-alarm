import Foundation

/// Uygulamayla birlikte gelen güçlü alarm sesleri (Resources/Sounds/*.wav, ~28 sn döngü).
struct AlarmSound: Identifiable, Hashable {
    let id: String
    let name: String
    let symbol: String

    static let siren    = AlarmSound(id: "siren",    name: "Siren",          symbol: "light.beacon.max")
    static let klaxon   = AlarmSound(id: "klaxon",   name: "Korna",          symbol: "horn.blast")
    static let digital  = AlarmSound(id: "digital",  name: "Dijital Bip",    symbol: "alarm")
    static let firebell = AlarmSound(id: "firebell", name: "Yangın Zili",    symbol: "bell.and.waves.left.and.right")
    static let nuclear  = AlarmSound(id: "nuclear",  name: "Nükleer Alarm",  symbol: "exclamationmark.triangle")
    static let chaos    = AlarmSound(id: "chaos",    name: "Kaos",           symbol: "waveform.path")

    static let all: [AlarmSound] = [siren, klaxon, digital, firebell, nuclear, chaos]

    static func with(id: String) -> AlarmSound {
        all.first { $0.id == id } ?? siren
    }

    /// AlarmKit'e verilen dosya adı (uygulama paketinde olmalı).
    var fileName: String { "\(id).wav" }

    var url: URL? { Bundle.main.url(forResource: id, withExtension: "wav") }
}
