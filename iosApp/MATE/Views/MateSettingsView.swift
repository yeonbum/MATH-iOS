import SwiftUI
import UniformTypeIdentifiers

struct MateSettingsView: View {
    @ObservedObject var files: MateModelFiles
    @EnvironmentObject private var engine: MateInferenceEngine
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("answerStyle") private var answerStyle = "균형 있게"
    @AppStorage("contextLength") private var contextLength = 8192
    @State private var importKind: MateModelFileKind = .language
    @State private var importing = false

    var body: some View {
        Form {
            Section("답변") {
                Picker("설명 방식", selection: $answerStyle) {
                    ForEach(MateAnswerStyle.allCases) { Text($0.rawValue).tag($0.rawValue) }
                }
                Picker("대화 메모리 (컨텍스트)", selection: $contextLength) {
                    Text("절약 · 2,048 토큰").tag(2048)
                    Text("표준 · 4,096 토큰").tag(4096)
                    Text("긴 풀이 · 8,192 토큰").tag(8192)
                }
                Text("긴 풀이를 위해 기본 8,192 토큰을 사용합니다. 메모리 부족으로 앱이 종료된다면 4,096 또는 2,048로 줄인 뒤 모델을 다시 준비해 주세요.")
                    .font(.caption).foregroundStyle(.secondary)
                Picker("화면 테마", selection: $appearance) {
                    Text("기기 설정").tag("system")
                    Text("밝게").tag("light")
                    Text("어둡게").tag("dark")
                }
            }
            Section("학습 준비") {
                HStack {
                    Label("언어 모델", systemImage: "cpu")
                    Spacer()
                    Image(systemName: files.languagePath == nil ? "circle.dashed" : "checkmark.circle.fill")
                        .foregroundStyle(files.languagePath == nil ? Color.secondary : Color.green)
                }
                Text(files.languageStatus)
                    .font(.caption).foregroundStyle(.secondary)
                Button("언어 모델 교체 또는 직접 가져오기") { importKind = .language; importing = true }
                HStack {
                    Label("이미지 모델", systemImage: "photo")
                    Spacer()
                    Image(systemName: files.visionPath == nil ? "circle.dashed" : "checkmark.circle.fill")
                        .foregroundStyle(files.visionPath == nil ? Color.secondary : Color.green)
                }
                Text(files.visionStatus)
                    .font(.caption).foregroundStyle(.secondary)
                Button("이미지 모델 교체 또는 직접 가져오기") { importKind = .vision; importing = true }
                HStack {
                    Label("학습 LoRA", systemImage: "function")
                    Spacer()
                    Image(systemName: files.loraPath == nil ? "circle.dashed" : "checkmark.circle.fill")
                        .foregroundStyle(files.loraPath == nil ? Color.secondary : Color.green)
                }
                Text(files.loraStatus)
                    .font(.caption).foregroundStyle(.secondary)
                Button("학습 LoRA(B120) 가져오기") { importKind = .lora; importing = true }
                HStack {
                    Label("학습 시스템 프롬프트", systemImage: "text.alignleft")
                    Spacer()
                    Image(systemName: files.systemPromptPath == nil ? "circle.dashed" : "checkmark.circle.fill")
                        .foregroundStyle(files.systemPromptPath == nil ? Color.secondary : Color.green)
                }
                Text(files.promptStatus)
                    .font(.caption).foregroundStyle(.secondary)
                Button("system_prompt.txt 가져오기") { importKind = .systemPrompt; importing = true }
                Button {
                    guard let model = files.languagePath, let vision = files.visionPath else { return }
                    engine.load(modelURL: model, visionURL: vision,
                                loraURL: files.loraPath,
                                systemPromptURL: files.systemPromptPath,
                                contextLength: contextLength) { _ in }
                } label: {
                    HStack {
                        Text(engine.busy ? "준비하는 중..." : engine.ready ? "모델 준비 완료" : "풀이 기능 준비하기")
                        Spacer()
                        if engine.busy { ProgressView() }
                    }
                }
                .disabled(files.languagePath == nil || files.visionPath == nil || engine.busy)
                if !engine.loadStatus.isEmpty {
                    Text(engine.loadStatus)
                        .font(.caption2)
                        .foregroundStyle(engine.ready ? Color.green : Color.red)
                }
                Button("내장 모델 다시 검사") { files.refresh() }
                Text(files.bundleDiagnostic)
                    .font(.caption2).foregroundStyle(.secondary)
                Text(files.message).font(.caption).foregroundStyle(.secondary)
                if let error = engine.errorMessage { Text(error).font(.caption).foregroundStyle(.red) }
            }
            Section("앱 정보") {
                LabeledContent("앱 이름", value: "MATE")
                LabeledContent("버전", value: "1.0")
                Text("문제를 촬영하고, 답변을 읽고, 궁금한 내용을 이어서 질문할 수 있어요.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .onAppear { files.refresh() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.data], allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls): if let url = urls.first { files.install(from: url, kind: importKind) }
            case .failure(let error): files.message = error.localizedDescription
            }
        }
    }
}
