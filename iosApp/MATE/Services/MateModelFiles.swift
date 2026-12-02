import Combine
import Foundation
import UniformTypeIdentifiers

@MainActor
final class MateModelFiles: ObservableObject {
    @Published var languagePath: URL?
    @Published var visionPath: URL?
    @Published var loraPath: URL?
    @Published var systemPromptPath: URL?
    @Published var busy = false
    @Published var message = ""
    @Published private(set) var languageStatus = "검사 전"
    @Published private(set) var visionStatus = "검사 전"
    @Published private(set) var loraStatus = "검사 전"
    @Published private(set) var promptStatus = "검사 전"
    @Published private(set) var bundleDiagnostic = ""

    private let folder: URL
    init() {
        folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MATE/Models", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        refresh()
    }

    // Always look at the real installed .app folder. This also works with models
    // inserted into Payload/MATE.app/Models BEFORE the IPA was signed.
    func refresh() {
        let fm = FileManager.default
        let importedLanguage = importedURL(for: "mate.languageGGUF")
        let importedVision = importedURL(for: "mate.visionGGUF")
        let importedLora = importedURL(for: "mate.loraGGUF")
        let importedPrompt = importedURL(for: "mate.systemPromptTXT")
        let bundledLanguage = bundledURL(named: "language.gguf")
        let bundledVision = bundledURL(named: "vision.gguf")
        let bundledLora = bundledURL(named: "adapter.gguf")
        let bundledPrompt = bundledURL(named: "system_prompt.txt")

        languagePath = importedLanguage ?? bundledLanguage
        visionPath = importedVision ?? bundledVision
        loraPath = importedLora ?? bundledLora
        systemPromptPath = importedPrompt ?? bundledPrompt

        languageStatus = status(path: languagePath, imported: importedLanguage != nil,
                                expected: "Models/language.gguf")
        visionStatus = status(path: visionPath, imported: importedVision != nil,
                              expected: "Models/vision.gguf")
        loraStatus = status(path: loraPath, imported: importedLora != nil,
                            expected: "Models/adapter.gguf (선택)")
        promptStatus = status(path: systemPromptPath, imported: importedPrompt != nil,
                              expected: "Models/system_prompt.txt (선택)")

        let modelsDirectory = Bundle.main.bundleURL.appendingPathComponent("Models", isDirectory: true)
        let names = (try? fm.contentsOfDirectory(atPath: modelsDirectory.path)) ?? []
        bundleDiagnostic = names.isEmpty
            ? "설치된 앱 내부의 Models 폴더가 비어 있거나 없습니다."
            : "앱 내부 Models 폴더: " + names.sorted().joined(separator: ", ")
    }

    private func importedURL(for key: String) -> URL? {
        guard let name = UserDefaults.standard.string(forKey: key) else { return nil }
        let candidate = folder.appendingPathComponent(name)
        return isValidFile(candidate) ? candidate : nil
    }

    private func bundledURL(named name: String) -> URL? {
        let candidates: [URL?] = [
            Bundle.main.bundleURL.appendingPathComponent("Models", isDirectory: true)
                .appendingPathComponent(name),
            Bundle.main.resourceURL?.appendingPathComponent("Models", isDirectory: true)
                .appendingPathComponent(name)
        ]
        return candidates.compactMap { $0 }.first(where: isValidFile)
    }

    private func isValidFile(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
              !isDirectory.boolValue,
              let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let count = attributes[.size] as? NSNumber else { return false }
        return count.int64Value > 0
    }

    private func status(path: URL?, imported: Bool, expected: String) -> String {
        guard let path else { return "찾지 못함 · 기대 위치: " + expected }
        let bytes = (try? FileManager.default.attributesOfItem(atPath: path.path)[.size]
                     as? NSNumber)?.int64Value ?? 0
        let size = String(format: "%.2f GB", Double(bytes) / 1_000_000_000.0)
        return (imported ? "사용자 파일" : "앱 내장") + " 인식됨 · " + size
    }

    func install(from pickedURL: URL, kind: MateModelFileKind) {
        guard !busy else { return }
        busy = true
        message = "파일을 가져오는 중입니다."
        let target = folder.appendingPathComponent(pickedURL.lastPathComponent)
        DispatchQueue.global(qos: .utility).async {
            let scoped = pickedURL.startAccessingSecurityScopedResource()
            defer { if scoped { pickedURL.stopAccessingSecurityScopedResource() } }
            do {
                guard pickedURL.pathExtension.lowercased() == kind.extensionName else {
                    throw MateFileError.invalidExtension
                }
                if kind == .systemPrompt {
                    let size = (try FileManager.default.attributesOfItem(atPath: pickedURL.path)[.size] as? NSNumber)?.int64Value ?? 0
                    guard size > 0 && size <= 16384 else { throw MateFileError.invalidPromptSize }
                }
                let tmp = target.deletingLastPathComponent().appendingPathComponent(UUID().uuidString + ".partial")
                try FileManager.default.copyItem(at: pickedURL, to: tmp)
                if FileManager.default.fileExists(atPath: target.path) {
                    _ = try FileManager.default.replaceItemAt(target, withItemAt: tmp)
                } else {
                    try FileManager.default.moveItem(at: tmp, to: target)
                }
                DispatchQueue.main.async { [weak self] in
                    UserDefaults.standard.set(target.lastPathComponent, forKey: kind.defaultsKey)
                    self?.busy = false
                    self?.refresh()
                    self?.message = "파일을 가져왔습니다. 모델이 로딩된 상태라면 다시 준비해 주세요."
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.busy = false
                    self?.message = "파일 가져오기 실패: \(error.localizedDescription)"
                }
            }
        }
    }

}

enum MateModelFileKind {
    case language, vision, lora, systemPrompt

    var defaultsKey: String {
        switch self {
        case .language: "mate.languageGGUF"
        case .vision: "mate.visionGGUF"
        case .lora: "mate.loraGGUF"
        case .systemPrompt: "mate.systemPromptTXT"
        }
    }

    var extensionName: String { self == .systemPrompt ? "txt" : "gguf" }
}

enum MateFileError: LocalizedError {
    case invalidExtension, invalidPromptSize
    var errorDescription: String? {
        switch self {
        case .invalidExtension: "GGUF 모델 또는 TXT 시스템 프롬프트를 선택해 주세요."
        case .invalidPromptSize: "시스템 프롬프트는 1~16384바이트 TXT 파일이어야 합니다."
        }
    }
}
