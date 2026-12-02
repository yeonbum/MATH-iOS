import Combine
import Foundation

// The mtmd/llama.cpp context is shared; all native operations must remain serial.
enum MateFinishReason {
    case eos
    case tokenLimit
    case contextLimit
}

struct MateGenerationResult {
    let reason: MateFinishReason
}

final class MateInferenceEngine: ObservableObject {
    @Published private(set) var busy = false
    @Published private(set) var ready = false
    @Published private(set) var stage = ""
    @Published private(set) var errorMessage: String?
    @Published private(set) var loadStatus = ""
    @Published private(set) var generationCanContinue = false

    private let queue = DispatchQueue(label: "dev.mateapp.inference", qos: .userInitiated)
    private var tokenSink: ((String) -> Void)?
    private var activeSession: UUID?

    func canContinue(sessionID: UUID) -> Bool {
        ready && !busy && generationCanContinue && activeSession == sessionID
    }

    func load(modelURL: URL, visionURL: URL, loraURL: URL? = nil,
              systemPromptURL: URL? = nil, contextLength: Int = 8192,
              completion: @escaping (Bool) -> Void) {
        guard !busy else { completion(false); return }
        busy = true
        stage = "모델을 준비하고 있어요"
        errorMessage = nil
        loadStatus = ""
        let model = modelURL.path
        let vision = visionURL.path
        let lora = loraURL?.path ?? ""
        let systemPrompt = systemPromptURL?.path ?? ""
        queue.async { [weak self] in
            guard let self else { return }
            let result = model.withCString { m in
                vision.withCString { v in
                    lora.withCString { l in
                        systemPrompt.withCString { p in
                            String(cString: mate_load(m, v, l, p, Int32(contextLength), 4, 8))
                        }
                    }
                }
            }
            DispatchQueue.main.async {
                self.busy = false
                self.ready = result.hasPrefix("OK:")
                // If native reloaded different weights/context, its previous chat KV-cache is gone.
                if !result.contains("reused") {
                    self.activeSession = nil
                    self.generationCanContinue = false
                }
                if !self.ready { self.errorMessage = result }
                self.loadStatus = result
                self.stage = ""
                completion(self.ready)
            }
        }
    }

    func generate(sessionID: UUID, imageURL: URL, prompt: String,
                  followUp: Bool, maxTokens: Int = 2048,
                  onToken: @escaping (String) -> Void,
                  completion: @escaping (Result<MateGenerationResult, Error>) -> Void) {
        guard !busy else { completion(.failure(MateNativeError.busy)); return }
        guard ready else { completion(.failure(MateNativeError.notReady)); return }
        if followUp && activeSession != sessionID {
            completion(.failure(MateNativeError.sessionChanged))
            return
        }
        activeSession = nil
        generationCanContinue = false
        let imagePath = imageURL.path
        launch(sessionID: sessionID, stageText: followUp ? "답변을 작성하고 있어요" : "문제를 분석하고 있어요",
               maxTokens: maxTokens, onToken: onToken, completion: completion) { budget, context in
            if followUp {
                return prompt.withCString {
                    String(cString: mate_followup($0, budget, mateSwiftToken, context))
                }
            }
            return imagePath.withCString { image in
                prompt.withCString { question in
                    String(cString: mate_generate_image(image, question, budget, mateSwiftToken, context))
                }
            }
        }
    }

    /// Keeps decoding the *same assistant turn*, not a fabricated follow-up question.
    func continueGeneration(sessionID: UUID, maxTokens: Int = 2048,
                            onToken: @escaping (String) -> Void,
                            completion: @escaping (Result<MateGenerationResult, Error>) -> Void) {
        guard !busy else { completion(.failure(MateNativeError.busy)); return }
        guard canContinue(sessionID: sessionID) else {
            completion(.failure(MateNativeError.noContinuation))
            return
        }
        generationCanContinue = false
        launch(sessionID: sessionID, stageText: "이전 답변을 이어서 작성하고 있어요",
               maxTokens: maxTokens, onToken: onToken, completion: completion) { budget, context in
            String(cString: mate_continue(budget, mateSwiftToken, context))
        }
    }

    private func launch(sessionID: UUID, stageText: String, maxTokens: Int,
                        onToken: @escaping (String) -> Void,
                        completion: @escaping (Result<MateGenerationResult, Error>) -> Void,
                        first: @escaping (Int32, UnsafeMutableRawPointer) -> String) {
        busy = true
        stage = stageText
        errorMessage = nil
        tokenSink = onToken
        let context = Unmanaged.passUnretained(self).toOpaque()
        queue.async { [weak self] in
            guard let self else { return }
            // Internal chunks remove the old 512-token cap. Stop on the model's EOS,
            // an explicit per-answer budget, cancellation, or a full context window.
            var remaining = max(1, min(maxTokens, 4096))
            let firstBudget = min(remaining, 768)
            var status = first(Int32(firstBudget), context)
            remaining -= firstBudget
            while remaining > 0 && status.hasSuffix("; token_limit") {
                let budget = min(remaining, 768)
                status = String(cString: mate_continue(Int32(budget), mateSwiftToken, context))
                remaining -= budget
            }
            DispatchQueue.main.async {
                self.busy = false
                self.tokenSink = nil
                self.stage = ""
                if status.hasPrefix("OK:") {
                    let reason: MateFinishReason
                    if status.hasSuffix("; eos") {
                        reason = .eos
                    } else if status.hasSuffix("; context_limit") {
                        reason = .contextLimit
                    } else if status.hasSuffix("; token_limit") {
                        reason = .tokenLimit
                    } else {
                        self.errorMessage = "Unknown generation status: \(status)"
                        completion(.failure(MateNativeError.failed(status)))
                        return
                    }
                    self.activeSession = sessionID
                    self.generationCanContinue = reason == .tokenLimit
                    completion(.success(MateGenerationResult(reason: reason)))
                } else {
                    self.activeSession = nil
                    self.generationCanContinue = false
                    self.errorMessage = status
                    completion(.failure(MateNativeError.failed(status)))
                }
            }
        }
    }

    func cancel() { mate_cancel() }

    fileprivate func receive(_ part: String) {
        DispatchQueue.main.async { [weak self] in self?.tokenSink?(part) }
    }
}

private let mateSwiftToken: @convention(c) (UnsafePointer<CChar>?, UnsafeMutableRawPointer?) -> Void = { text, context in
    guard let text, let context else { return }
    let engine = Unmanaged<MateInferenceEngine>.fromOpaque(context).takeUnretainedValue()
    engine.receive(String(cString: text))
}

enum MateNativeError: LocalizedError {
    case busy, notReady, sessionChanged, noContinuation, failed(String)
    var errorDescription: String? {
        switch self {
        case .busy: "이미 다른 답변을 작성하고 있어요."
        case .notReady: "먼저 설정에서 모델 파일을 가져오고 준비해 주세요."
        case .sessionChanged: "과거 대화를 이어가려면 먼저 이미지를 다시 분석해 주세요."
        case .noContinuation: "이어 생성할 수 있는 답변이 없습니다. 이미지를 다시 분석해 주세요."
        case let .failed(error): error
        }
    }
}
