# MATE iOS 내장 GGUF 인식/진단 패치

## 이번 수정의 목적
- 설치된 앱의 실제 `Bundle.main.bundleURL/Models/language.gguf` 및 `vision.gguf` 직접 확인
- 앱 번들/리소스 URL 폴백 모두 지원
- 설정 화면에 내장 모델 인식 여부, 각 파일 크기, Models 폴더 내용 표시
- 첫 이미지 또는 `풀이 시작하기`에서 모델 미준비 시 자동 로딩 시도
- 모델 없음 vs 파일 발견했으나 llama.cpp 초기화 실패를 구분해 오류 표시

## 바꿀 파일 (모델 재양자화 불필요)
- iosApp/MATE/Services/MateModelFiles.swift
- iosApp/MATE/Views/MateChatView.swift
- iosApp/MATE/Views/MateSettingsView.swift

## 적용 순서
1. 위 3개 파일을 기존 MATE_iOS_Port_v1 폴더에 같은 경로로 덮어쓰기
2. PowerShell에서 아래 실행:

```powershell
cd C:\Users\Yeonbum\AndroidStudioProjects\MATE_iOS_Port_v1
git add iosApp/MATE/Services/MateModelFiles.swift iosApp/MATE/Views/MateChatView.swift iosApp/MATE/Views/MateSettingsView.swift
git commit -m "Diagnose and auto-load bundled Qwen models"
git push origin main
```

3. GitHub Actions > `MATE iPhone Unsigned IPA` 에서 **새 빌드 수동 실행** (push만으로 실행되지 않음)
4. Windows에서 **새 빌드로 내려받은** `MATE-unsigned.ipa`에 기존 Python 모델 패키저로 GGUF 2개 삽입
5. 기존 iPhone 앱과 구분해 새 IPA를 무료 서명 후 설치하고 설정 > 학습 준비에서 상태 확인

## 기대 결과
- 언어 모델: `앱 내장 인식됨 · 1.79 GB`
- 이미지 모델: `앱 내장 인식됨 · 0.45 GB`
- 두 모델이 인식되면 사진 풀이 시 바로 모델 로딩 시도

`찾지 못함`이면 **서명/설치된 앱 번들에 모델이 없는 것** 또는 파일 경로가 달라진 상태입니다. `모델 파일은 발견했지만 로딩 실패`이면 파일 패키징은 됐고 메모리·GGUF 호환·네이티브 초기화를 별도로 진단해야 합니다.

## 확인명령 (기존 IPA를 검사하기 위한 Windows PowerShell)
```powershell
python -c "import zipfile; z=zipfile.ZipFile(r'C:\model\MATE-with-models-unsigned.ipa'); print(*[(x.filename,x.file_size) for x in z.infolist() if x.filename.endswith('.gguf')],sep='\n')"
```

## 주의
- 이 패치는 iPhone에서 직접 실행 검증된 것이 아니라 Swift 소스 파싱 검증까지만 수행했습니다.
- IPA에 GGUF 두 개가 있다는 사실과 실제 설치된 iPhone 앱에서 파일을 인식한다는 사실은 별개입니다.
- 이미 서명한 앱을 수정하면 서명이 깨집니다. 모델 삽입을 먼저, 서명은 마지막에 해야 합니다.
- iPhone 설치가 무조건 성공한다거나 Metal 추론 속도를 보장하지 않습니다.
