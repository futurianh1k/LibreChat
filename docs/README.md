# LibreChat 운영 문서

이 디렉터리는 LibreChat의 AI 공급자 설정, Docker 시스템 구성, 사용자 운영 절차와 관련 대화 기록을 관리한다.

## 문서 목록

| 문서 | 설명 |
|---|---|
| [대화 기록](conversations/CONV-20260812-001.md) | Furiosa/OpenAI 연동과 Docker 구성에 관한 질문 및 답변 기록 |
| [시스템 구성도](system-architecture.md) | 컨테이너, 네트워크, 데이터 흐름, 영구 저장소 구성 |
| [사용자 매뉴얼](user-manual.md) | 최초 설정, 실행, 모델 사용, 점검, 종료 및 문제 해결 절차 |

## 보안 원칙

- 실제 API 키, JWT secret, 세션 secret은 문서와 Git에 기록하지 않는다.
- 비밀값은 프로젝트 루트의 `.env`에만 저장한다.
- 예제에는 환경변수 이름과 자리표시자만 사용한다.
- 운영 환경에서는 기본 데이터베이스 암호와 `latest` 이미지 태그를 별도로 검토한다.

## 문서 기준

- 대화 ID: `CONV-YYYYMMDD-NNN`
- 대화 항목 ID: `<대화 ID>-EX-NNN`
- 최초 작성일: 2026-08-12
- 기준 설정 버전: LibreChat configuration `1.3.13`
