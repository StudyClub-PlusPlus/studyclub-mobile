extension StudyPhase {
    var displayText: String {
        switch self {
        case .recruiting: "모집 중"
        case .upcoming: "시작 예정"
        case .ongoing: "진행 중"
        case .closed: "종료"
        }
    }
}
