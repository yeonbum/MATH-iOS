# MATE iOS 사진 크롭 화면 개선 패치

교체 대상: `iosApp/MATE/Views/MateCropView.swift` **한 파일만**

## 해결하는 문제
- 박스의 **모서리 4개 + 변 중앙 4개**를 손가락으로 드래그하여 직접 크기 조절
- 박스 안쪽을 드래그하여 전체 영역 이동
- 이미지의 EXIF 방향을 화면 표시와 실제 잘라내기에 동일하게 적용
- 화면의 aspect-fit 여백을 고려하고, ZStack에 명시적인 전체 좌표계 부여
- 보이는 선택 영역과 CGImage 픽셀 크롭 위치의 일치
- 잘린 사진을 직접 확인하는 `선택 영역 미리보기` 버튼
- 크롭 실패 시 원본 전체 사진을 조용히 넘기지 않고 오류 표시

## 적용
1. ZIP을 풀고 `iosApp/MATE/Views/MateCropView.swift`를 기존 프로젝트의 동일 경로에 덮어씁니다.
2. Windows PowerShell:

```powershell
cd C:\Users\Yeonbum\AndroidStudioProjects\MATE_iOS_Port_v1
git add iosApp/MATE/Views/MateCropView.swift
git commit -m "Fix iOS crop gesture handles and image coordinate mapping"
git push origin main
```

3. GitHub Actions에서 **MATE iPhone Unsigned IPA** 워크플로를 실행합니다.
4. 가장 최근 빌드 Artifact의 새 `MATE-unsigned.ipa`를 다운로드합니다.
5. 모델이 내장된 버전을 사용 중이라면 **새 IPA를 대상으로** 기존 `bundle_gguf_into_ipa.py`를 다시 실행한 뒤 서명·설치해야 합니다. 기존 서명된 앱을 직접 수정할 수는 없습니다.

```powershell
python .\tools\bundle_gguf_into_ipa.py `
  --ipa "C:\model\MATE-unsigned.ipa" `
  --model "C:\model\alloc3_44.gguf" `
  --vision "C:\model\mmproj.gguf" `
  --out "C:\model\MATE-with-models-cropfix-unsigned.ipa"
```

## iPhone에서 검증
- 세로 사진과 가로 사진 각각에서 박스를 움직이고 모서리 손잡이로 줄이기
- `선택 영역 미리보기`에서 글자가 박스 안의 내용과 같은지 확인
- 최종 `이 영역으로 질문하기`에서 기록된 이미지가 미리보기와 같은지 확인

## 참고
- 모델·추론 코드와 기록 처리 코드는 바꾸지 않습니다.
- 이 패치의 Swift 파싱은 로컬에서 확인할 수 있지만, iPhone에서의 UI 제스처는 실제 기기에서 추가 확인이 필요합니다.
