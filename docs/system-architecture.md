# LibreChat 시스템 구성도

## 1. 문서 정보

| 항목 | 값 |
|---|---|
| 기준일 | 2026-08-12 |
| 구성 버전 | `1.3.13` |
| 배포 방식 | Docker Compose |
| 기본 사용자 URL | `http://localhost:3080` |
| 기본 관리자 URL | `http://localhost:3000` |

## 2. 논리 구성도

```mermaid
flowchart LR
    User[사용자 브라우저] -->|HTTP :3080| API[LibreChat API]
    Admin[관리자 브라우저] -->|HTTP :3000| Panel[Admin Panel]
    Panel -->|Compose 내부 HTTP| API

    API -->|MongoDB protocol| Mongo[(MongoDB)]
    API -->|HTTP| Meili[Meilisearch]
    API -->|HTTP| RAG[RAG API]
    RAG -->|PostgreSQL protocol| Vector[(PostgreSQL + pgvector)]

    API -->|HTTPS + OPENAI_API_KEY| OpenAI[OpenAI API]
    API -->|HTTPS + FURIOSA_LLM_API_KEY| Furiosa[Furiosa OpenAI-compatible API]

    API --- Env[.env]
    API --- Config[librechat.yaml]
```

## 3. 컨테이너 구성

| Compose 서비스 | 컨테이너 | 이미지 | 역할 | 호스트 공개 포트 |
|---|---|---|---|---|
| `api` | `LibreChat` | `registry.librechat.ai/danny-avila/librechat-dev:latest` | 웹 UI 및 핵심 API | `${PORT}`, 기본 3080 |
| `admin-panel` | `admin-panel` | `registry.librechat.ai/clickhouse/librechat-admin-panel:latest` | 관리자 UI | 기본 3000 |
| `mongodb` | `chat-mongodb` | `mongo:8.0.20` | 사용자, 설정, 대화 원본 데이터 | 없음 |
| `meilisearch` | `chat-meilisearch` | `getmeili/meilisearch:v1.35.1` | 메시지 검색 인덱스 | 없음 |
| `vectordb` | `vectordb` | `pgvector/pgvector:0.8.0-pg15-trixie` | RAG 임베딩 벡터 저장 | 없음 |
| `rag_api` | `rag_api` | `registry.librechat.ai/danny-avila/librechat-rag-api-dev-lite:latest` | 파일 처리, 임베딩, 문서 검색 | 없음 |

호스트 포트가 없는 서비스는 Compose가 생성한 기본 내부 네트워크에서만 접근한다. 컨테이너는 `mongodb`, `meilisearch`, `rag_api`, `vectordb`, `api` 같은 서비스 이름을 DNS 호스트 이름으로 사용한다.

## 4. 시작 의존 관계

```mermaid
flowchart TD
    Vector[vectordb] --> RAG[rag_api]
    RAG --> API[api]
    Mongo[mongodb] --> API
    API --> Panel[admin-panel]
    Meili[meilisearch] -. API가 주소로 연결 .-> API
```

`depends_on`은 컨테이너 시작 순서만 제어하며 애플리케이션의 완전한 준비 상태까지 보장하지 않는다.

## 5. AI 공급자 구성

### OpenAI

- LibreChat 내장 OpenAI endpoint를 사용한다.
- 서버 공용 키: `.env`의 `OPENAI_API_KEY`에 실제 키를 설정한다.
- 사용자별 키: `OPENAI_API_KEY=user_provided`를 유지하고 UI에서 사용자가 입력한다.

### Furiosa

- `librechat.yaml`의 custom endpoint를 사용한다.
- API 형식: OpenAI-compatible `/v1/chat/completions`
- 기본 URL: `https://endpoint.access.furiosa.dev/v1`
- 기본 모델: `furiosa-ai/Qwen3-32B-FP8`
- 인증값: `.env`의 `FURIOSA_LLM_API_KEY`
- 실제 계약 또는 배포 환경의 endpoint와 모델 ID가 다르면 `librechat.yaml`을 변경해야 한다.

호스트 PC에서 Furiosa-LLM을 직접 서비스한다면 컨테이너 기준 URL은 보통 다음과 같다.

```yaml
baseURL: 'http://host.docker.internal:8000/v1'
```

## 6. 설정 파일 결합

Docker Compose는 다음 두 파일을 자동 병합한다.

```text
docker-compose.yml
docker-compose.override.yaml
```

override 파일은 다음 마운트를 `api` 서비스에 추가한다.

```text
호스트 ./librechat.yaml -> 컨테이너 /app/librechat.yaml (read-only)
```

`.env`는 기본 Compose 파일에 의해 다음 위치로 마운트된다.

```text
호스트 ./.env -> 컨테이너 /app/.env
```

## 7. 데이터 저장 구성

| 데이터 | 저장 방식 | 위치 | `docker compose down` 후 유지 |
|---|---|---|---|
| MongoDB | bind mount | `./data-node` | 예 |
| Meilisearch | bind mount | `./meili_data_v1.35.1` | 예 |
| 업로드 | bind mount | `./uploads` | 예 |
| 이미지 | bind mount | `./images` | 예 |
| 로그 | bind mount | `./logs` | 예 |
| Skill | bind mount | `./skill` | 예 |
| pgvector | named volume | `pgdata2` | 예 |
| LibreChat 내부 데이터 | named volume | `librechat-data` | 예 |

`docker compose down -v`는 named volume을 제거할 수 있으므로 데이터 초기화 목적이 아니라면 사용하지 않는다.

## 8. 주요 환경변수

| 변수 | 역할 | 기본/권장 값 |
|---|---|---|
| `PORT` | LibreChat 공개 포트 | `3080` |
| `OPENAI_API_KEY` | OpenAI 인증 | 실제 키 또는 `user_provided` |
| `FURIOSA_LLM_API_KEY` | Furiosa 인증 | 실제 발급 키 |
| `ADMIN_PANEL_SESSION_SECRET` | 관리자 세션 암호화 | 32자 이상 랜덤 값 |
| `MEILI_MASTER_KEY` | Meilisearch 인증 | 고유 랜덤 값 |
| `CREDS_KEY`, `CREDS_IV` | 저장된 자격증명 보호 | 운영 시 고정된 고유 값 |
| `JWT_SECRET`, `JWT_REFRESH_SECRET` | 인증 토큰 서명 | 운영 시 고정된 고유 값 |
| `RAG_PORT` | RAG API 포트 | 기본 `8000` |

## 9. 운영상 검토 사항

- MongoDB는 `mongod --noauth`로 실행된다. 포트가 호스트에 공개되지 않는 현재 구조를 유지해야 한다.
- pgvector의 사용자와 암호가 Compose 파일에 기본값으로 들어 있다. 운영 배포 전 환경변수 기반 비밀값으로 변경하는 것이 권장된다.
- 일부 이미지가 `latest` 태그를 사용한다. 재현 가능한 운영 배포에는 검증한 버전 태그 고정이 권장된다.
- 외부 공개 운영에서는 TLS 종료 reverse proxy, 안전한 도메인, secure cookie, 방화벽 정책이 필요하다.
- `.env`, `librechat.yaml`의 실제 비밀정보와 데이터 디렉터리는 적절한 파일 권한 및 백업 정책으로 보호해야 한다.
