import Foundation

struct FormattedInstant: Equatable, Hashable, Sendable {
    let instant: String
    let displayTimeZone: String
    let localDate: String
    let localTime: String
    let clock24: Bool
    let abbreviation: String?
    let offsetLabel: String
    let dDay: Int?
}
