import XCTest
@testable import studyclub

final class AuthMapperTests: XCTestCase {
    func testToMemberMapsDiscordFieldsAndTrimsBlankValues() throws {
        let linked = AccountDTO(
            id: 1,
            nickname: " 수연 ",
            onboardingCompletedAt: "2026-10-01T00:00:00Z",
            discordLinked: true,
            discordHandle: "  study_handle  ",
            discordNickname: "  디코닉네임  "
        )
        XCTAssertEqual(
            try linked.toMember(),
            Member(
                nickname: "수연",
                discordLinked: true,
                discordHandle: "study_handle",
                discordNickname: "디코닉네임"
            )
        )

        let blankStrings = AccountDTO(
            id: 1,
            nickname: "수연",
            onboardingCompletedAt: "2026-10-01T00:00:00Z",
            discordLinked: true,
            discordHandle: "   \n ",
            discordNickname: " \t "
        )
        XCTAssertEqual(
            try blankStrings.toMember(),
            Member(
                nickname: "수연",
                discordLinked: true,
                discordHandle: nil,
                discordNickname: nil
            )
        )

        let legacyOmitted = AccountDTO(
            id: 1,
            nickname: "수연",
            onboardingCompletedAt: "2026-10-01T00:00:00Z"
        )
        XCTAssertEqual(
            try legacyOmitted.toMember(),
            Member(
                nickname: "수연",
                discordLinked: false,
                discordHandle: nil,
                discordNickname: nil
            )
        )
    }
}
