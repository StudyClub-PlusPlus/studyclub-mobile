import Foundation

struct FormattedInstantDTO: Decodable, Equatable, Sendable {
    let instant: String
    let displayTimeZone: String
    let localDate: String
    let localTime: String
    let clock24: Bool?
    let abbreviation: String?
    let offsetLabel: String
    let dDay: Int?

    func toDomain() -> FormattedInstant {
        FormattedInstant(
            instant: instant,
            displayTimeZone: displayTimeZone,
            localDate: localDate,
            localTime: localTime,
            clock24: clock24 ?? true,
            abbreviation: abbreviation,
            offsetLabel: offsetLabel,
            dDay: dDay
        )
    }
}
