import Foundation

enum MateRole: String, Codable { case user, assistant }

struct MateMessage: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var role: MateRole
    var text: String
    var date: Date = Date()
    var complete: Bool = true
}

struct MateSession: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String = "새 질문"
    var imageName: String
    var createdAt: Date = Date()
    var modifiedAt: Date = Date()
    var favorite: Bool = false
    var messages: [MateMessage] = []
}

enum MateAnswerStyle: String, CaseIterable, Identifiable {
    case concise = "핵심 위주"
    case balanced = "균형 있게"
    case detailed = "자세하게"
    var id: String { rawValue }
    var instruction: String {
        switch self {
        case .concise: return "핵심 근거를 간결하고 명확하게 설명해 주세요."
        case .balanced: return "중요한 풀이 과정과 근거를 차근차근 충분히 설명해 주세요."
        case .detailed: return "계산 과정과 이유를 빠뜨리지 않고 친절하게 자세히 설명해 주세요."
        }
    }
}

enum MatePrompt {
    static func first(style: MateAnswerStyle, trained: Bool = false) -> String {
        // Even when LoRA is loaded, keep formatting consistent with the
        // separately bundled compact system_prompt.txt. The old LoRA branch
        // asked for \\boxed{} and conflicted with the new app instruction.
        let conciseInstruction = trained
            ? "학습된 수학 풀이 모델로서 이미지 속 문제를 한국어로 정확하고 간결하게 풀어 주세요. "
            : "이미지 속 수학 문제를 한국어로 정확하고 간결하게 풀어 주세요. "
        return conciseInstruction + style.instruction +
            " 문제를 불필요하게 다시 쓰거나 고정된 단계 제목을 붙이지 마세요." +
            " 수식은 반드시 \\(...\\) 또는 \\[...\\]로 감싸세요." +
            " \\boxed는 사용하지 말고, 마지막에 정답: ... 형식으로 답하세요."
    }
}
