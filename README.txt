MATE iOS runtime patch - dynamic llama.framework embed

원인 후보:
- 이전 project.yml은 Vendor/llama.xcframework 링크만 하고(embed: false),
  빌드 단계에서 생성한 dynamic llama.framework를 MATE.app 안에 복사하지 않습니다.
- iOS 앱 실행 후 홈 화면으로 돌아온 현상은 dyld가 프레임워크를 찾지 못해
  앱이 종료될 때 발생할 수 있습니다.
- 정확한 충돌 원인은 아직 런타임 로그로 확정되지 않았습니다.

적용 방법:
1. project.yml을 기존 MATE_iOS_Port_v1/project.yml로 덮어쓰기
2. Windows PowerShell에서 다음 실행:
   git add project.yml
   git commit -m "Embed dynamic llama framework in iOS app"
   git push origin main
3. GitHub Actions의 새로운 빌드에서 시뮬레이터 화면 검사

참고:
- 변경은 embed: false -> embed: true 한 줄뿐입니다.
- GGUF 모델, mmproj, SwiftUI, C++ 추론 소스는 변경하지 않습니다.
- 여전히 홈 화면이면 런타임 crash/dyld 로그를 수집해야 합니다.
