import Foundation

struct StudyCardCellViewModel: Identifiable, Hashable {
    let id: String
    let category: String
    let title: String
    let summary: String
    let memberText: String
    let statusText: String

    init(id: Study.ID, category: String, title: String, summary: String, memberText: String, statusText: String) {
        self.id = id
        self.category = category
        self.title = title
        self.summary = summary
        self.memberText = memberText
        self.statusText = statusText
    }

    init(study: Study) {
        id = study.id
        category = study.category.displayText
        title = study.title
        summary = study.summary
        let baseMemberText: String
        if let capacity = study.capacity {
            baseMemberText = "참여 \(study.participantCount)/\(capacity)명"
        } else {
            baseMemberText = "참여 \(study.participantCount)명 · 정원 제한 없음"
        }
        if let schedule = study.schedule?.trimmingCharacters(in: .whitespacesAndNewlines),
           !schedule.isEmpty {
            memberText = "\(baseMemberText) · \(schedule)"
        } else {
            memberText = baseMemberText
        }
        switch study.phase {
        case .recruiting:
            statusText = study.closingSoon ? "\(study.phase.displayText) · 마감 임박" : study.phase.displayText
        case .upcoming, .ongoing, .closed:
            statusText = study.phase.displayText
        }
    }
}
