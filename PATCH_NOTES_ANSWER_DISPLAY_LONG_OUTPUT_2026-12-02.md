# MATE iOS — 답변 표시/긴 풀이 수정 (2026-12-02)

## 해결한 문제

1. **생성 중 색상 갑작스러운 변경 / WebView 깜빡임:** LaTeX 마커가 나타난 순간 SwiftUI `Text`에서 `WKWebView`로 전환하며 매 토큰마다 WebView HTML을 다시 로드하던 흐름을 변경했습니다. 생성 중에는 네이티브 SwiftUI `Text`, 완료 후에만 KaTeX를 사용합니다.
2. **수식 WebView 다크 모드 대비:** 기존 고정 글자색(`#202436`)을 기기/앱 테마 기반으로 맞추고 투명 배경을 명시했습니다. 앱 테마가 실제로 바뀌면 답변도 동일 테마를 따릅니다.
3. **긴 풀이 잘림:** 기존 840pt HTML 높이 상한을 없애고 DOM/KaTeX 높이를 `ResizeObserver`로 갱신합니다. 수식 WebView의 자체 세로 스크롤은 비활성화하고 상위 채팅 스크롤을 사용합니다.
4. **너무 짧은 생성:** 기존 답변당 `maxTokens: 512`를 설명 방식에 따라 1024/2048/3584토큰으로 늘렸습니다. 내부에서는 768토큰 단위로 연속 디코딩합니다.
5. **컨텍스트 제한:** 기존 2048토큰 상한을 최대 8192로 높이고 설정에서 2048/4096/8192를 선택하도록 했습니다. 기본값은 8192입니다.
6. **정상 종료와 중단 구분:** native 반환값에 `eos`, `token_limit`, `context_limit`을 명시했습니다. 토큰 제한에 도달하면 **이어서 생성하기** 버튼을 제공하고, 같은 KV 캐시에서 **새 사용자 턴을 끼워 넣지 않고** 디코딩을 이어갑니다. 컨텍스트가 가득 차면 안내합니다.

## 수정 파일

- `iosApp/MATE/Views/MateMathText.swift`
- `iosApp/MATE/Views/MateChatView.swift`
- `iosApp/MATE/Views/MateSettingsView.swift`
- `iosApp/MATE/Services/MateInferenceEngine.swift`
- `iosApp/Native/MateBridge.h`
- `iosApp/Native/MateEngine.mm`

기존 카메라/크롭·GitHub unsigned IPA 워크플로·LoRA 삽입 스크립트는 유지합니다.

## 적용/배포

1. ZIP을 풀어 **기존 프로젝트 최상위 폴더에 같은 경로로 덮어쓰기**합니다. ZIP 자체의 최상위 폴더는 `MATE_iOS_Port_v1`입니다.
2. PowerShell에서 프로젝트 루트로 이동해 `git add -A; git commit -m "Fix streaming theme and long answer generation"; git push origin HEAD`를 실행합니다.
3. GitHub → Actions → **MATE iPhone Unsigned IPA**를 새로 실행합니다. **기존 IPA에는 코드 변경이 반영되지 않습니다.**
4. 새로 생성된 `MATE-unsigned.ipa`에 기존 GGUF 언어 모델, mmproj, LoRA GGUF, 선택적으로 system_prompt.txt를 **다시 삽입**하고, 해당 IPA를 서명한 뒤 재설치합니다.
5. 설정에서 긴 풀이가 느리거나 메모리 부족이 생기면 컨텍스트를 4096/2048로 낮추고 '풀이 기능 준비하기'를 다시 누릅니다.

## 검증 범위

- Linux `swiftc -frontend -parse` Swift 문법 검사 통과
- `scripts/check_sources.py`: 11개 Swift 파일, plist, 리소스 구조 및 스크립트 검사 통과
- Swift/native bridge API 이름, 토큰 상태, 높이 제한 제거에 대한 정적 확인 통과
- **macOS Xcode 타입 검사/빌드, iPhone 런타임/모델 메모리 측정은 수행하지 못했습니다.** GitHub Actions 및 기기 테스트가 필요합니다.

## 남는 기술적 제한

컨텍스트 윈도 크기와 기기 메모리는 유한합니다. 8192 컨텍스트도 가득 찰 수 있으며, 이때는 이어서 생성할 수 없습니다. 또한 자세한 설명의 최대 토큰 예산에 도달했을 때는 무한 생성을 막기 위해 버튼으로 추가 생성을 선택하도록 했습니다.
