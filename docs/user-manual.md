# LibreChat 사용자 및 운영 매뉴얼

## 1. 목적

이 문서는 Docker Compose로 LibreChat을 실행하고 OpenAI와 Furiosa LLM을 선택해 사용하는 절차를 설명한다. 명령은 프로젝트 루트 `D:\works0812\LibreChat`에서 실행한다.

## 2. 사전 준비

- Docker Desktop 또는 Docker Engine과 Docker Compose plugin
- Furiosa API key와 해당 계정에서 사용할 수 있는 endpoint/model 정보
- OpenAI를 사용할 경우 OpenAI API key
- 3080 및 3000 포트를 사용할 수 있는 로컬 환경

설치 상태를 확인한다.

```powershell
docker --version
docker compose version
```

## 3. 최초 환경 설정

### 3.1 `.env` 생성

```powershell
Copy-Item .env.example .env
```

`.env`는 비밀정보를 포함하므로 Git에 커밋하거나 채팅, 이슈, 로그에 붙여 넣지 않는다.

### 3.2 AI API 키 입력

서버가 공용 OpenAI 키를 사용하게 하려면 다음 값을 입력한다.

```dotenv
OPENAI_API_KEY=실제_OpenAI_API_KEY
FURIOSA_LLM_API_KEY=실제_Furiosa_API_KEY
```

각 사용자가 UI에서 자신의 OpenAI 키를 입력하게 하려면 다음 값을 유지한다.

```dotenv
OPENAI_API_KEY=user_provided
```

### 3.3 필수 운영 secret 입력

관리자 패널을 실행하려면 최소 32자의 값을 설정한다.

```dotenv
ADMIN_PANEL_SESSION_SECRET=32자_이상의_랜덤값
```

PowerShell에서 32바이트 랜덤 값을 생성하는 예:

```powershell
[Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32)).ToLower()
```

운영 환경에서는 다음 값도 각각 별도의 랜덤 값으로 고정한다.

```dotenv
CREDS_KEY=고유한_랜덤값
CREDS_IV=고유한_랜덤값
JWT_SECRET=고유한_랜덤값
JWT_REFRESH_SECRET=고유한_랜덤값
MEILI_MASTER_KEY=고유한_랜덤값
```

## 4. Furiosa 설정 확인

`librechat.yaml`의 기본 설정은 다음과 같다.

```yaml
- name: 'Furiosa'
  apiKey: '${FURIOSA_LLM_API_KEY}'
  baseURL: 'https://endpoint.access.furiosa.dev/v1'
  models:
    default:
      - 'furiosa-ai/Qwen3-32B-FP8'
    fetch: false
```

발급받은 endpoint 또는 모델 ID가 다르면 이 파일의 `baseURL`, `models.default`, `titleModel`을 실제 값으로 변경한다.

호스트 PC에서 Furiosa-LLM을 직접 실행할 때는 Docker 컨테이너에서 호스트를 찾을 수 있도록 다음과 같이 설정할 수 있다.

```yaml
baseURL: 'http://host.docker.internal:8000/v1'
```

## 5. 구성 검증

`.env` 작성 후 Compose 병합 결과를 검사한다.

```powershell
docker compose config --quiet
```

오류가 없으면 출력 없이 종료된다. 전체 병합 결과가 필요하면 다음을 실행한다.

```powershell
docker compose config
```

출력 결과에는 환경변수가 표시될 수 있으므로 외부에 공유하기 전에 비밀값 노출 여부를 확인한다.

## 6. 실행

이미지를 내려받고 서비스를 백그라운드로 실행한다.

```powershell
docker compose pull
docker compose up -d
```

상태를 확인한다.

```powershell
docker compose ps
```

정상적인 경우 주요 컨테이너가 `Up` 또는 `running` 상태로 표시된다.

## 7. 접속 및 기본 사용

### LibreChat

브라우저에서 다음 주소로 접속한다.

```text
http://localhost:3080
```

1. 계정을 만들거나 로그인한다.
2. 새 대화를 생성한다.
3. 모델 선택 메뉴에서 OpenAI 또는 Furiosa AI를 선택한다.
4. Furiosa를 선택했다면 `furiosa-ai/Qwen3-32B-FP8` 모델을 선택한다.
5. 메시지를 전송하고 응답을 확인한다.

`OPENAI_API_KEY=user_provided`인 경우 OpenAI를 처음 사용할 때 LibreChat UI에서 개인 API 키를 입력해야 한다.

### Admin Panel

기본 주소:

```text
http://localhost:3000
```

Admin Panel이 시작되지 않으면 `.env`의 `ADMIN_PANEL_SESSION_SECRET`이 비어 있지 않고 32자 이상인지 확인한다.

## 8. 로그와 상태 점검

전체 로그:

```powershell
docker compose logs -f
```

LibreChat API 로그:

```powershell
docker compose logs -f api
```

최근 200줄만 확인:

```powershell
docker compose logs --tail 200 api
```

RAG 또는 데이터베이스 로그:

```powershell
docker compose logs -f rag_api
docker compose logs -f mongodb
docker compose logs -f vectordb
```

로그 추적을 종료할 때는 `Ctrl+C`를 누른다. 컨테이너는 계속 실행된다.

## 9. 설정 변경 적용

API 키나 `librechat.yaml`을 수정한 후 API를 다시 시작한다.

```powershell
docker compose restart api
```

Compose 구조 또는 이미지 설정을 변경했다면 컨테이너를 재생성한다.

```powershell
docker compose up -d --force-recreate
```

## 10. 업데이트

새 이미지를 내려받고 서비스를 재생성한다.

```powershell
docker compose pull
docker compose up -d
```

업데이트 전에는 MongoDB, 업로드 파일, pgvector volume 등 필요한 데이터를 백업한다. `latest` 이미지 업데이트는 애플리케이션 동작을 변경할 수 있다.

## 11. 종료와 재시작

일시 중지:

```powershell
docker compose stop
```

다시 시작:

```powershell
docker compose start
```

컨테이너와 네트워크를 제거하되 데이터를 유지:

```powershell
docker compose down
```

named volume까지 삭제하는 다음 명령은 초기화가 명확히 필요한 경우에만 사용한다.

```powershell
docker compose down -v
```

## 12. 문제 해결

### `.env not found`

원인: 프로젝트 루트에 `.env`가 없다.

```powershell
Copy-Item .env.example .env
```

키와 secret을 입력한 후 다시 실행한다.

### `no port specified` 또는 포트 값 오류

`.env`에 다음 값이 있는지 확인한다.

```dotenv
PORT=3080
```

### 포트가 이미 사용 중임

LibreChat 포트를 변경한다.

```dotenv
PORT=3081
DOMAIN_CLIENT=http://localhost:3081
DOMAIN_SERVER=http://localhost:3081
```

Admin Panel 포트 충돌은 다음과 같이 변경한다.

```dotenv
ADMIN_PANEL_PORT=3001
```

### Furiosa가 모델 목록에 나타나지 않음

1. `docker-compose.override.yaml` 파일이 존재하는지 확인한다.
2. `docker compose config`에서 `/app/librechat.yaml` 마운트를 확인한다.
3. `librechat.yaml` YAML 들여쓰기를 확인한다.
4. `docker compose restart api`를 실행한다.
5. `docker compose logs --tail 200 api`에서 설정 로드 오류를 확인한다.

### Furiosa 인증 오류

1. `.env`의 `FURIOSA_LLM_API_KEY`가 비어 있지 않은지 확인한다.
2. 키 앞뒤의 불필요한 따옴표와 공백을 제거한다.
3. 발급받은 endpoint URL과 `baseURL`이 같은지 확인한다.
4. 계정에서 설정된 모델 ID를 사용할 권한이 있는지 확인한다.

### OpenAI 인증 오류

- 서버 공용 키 방식이면 `OPENAI_API_KEY`가 유효한지 확인한다.
- 사용자별 키 방식이면 값이 정확히 `user_provided`인지 확인하고 UI에서 개인 키를 다시 입력한다.
- 키를 로그나 화면 캡처에 노출하지 않는다.

### 컨테이너에서 호스트 Furiosa 서버에 연결할 수 없음

`localhost` 대신 다음 주소를 사용한다.

```text
http://host.docker.internal:8000/v1
```

호스트의 Furiosa 서버가 `127.0.0.1`에만 제한되지 않고 Docker에서 접근 가능한 인터페이스에 바인딩되어 있는지와 방화벽 정책을 확인한다.

## 13. 안전한 운영 체크리스트

- [ ] `.env`가 Git 추적 대상이 아닌지 확인했다.
- [ ] 모든 API 키와 secret을 고유한 값으로 설정했다.
- [ ] MongoDB와 pgvector 포트를 외부에 공개하지 않았다.
- [ ] 운영 배포에서 TLS와 secure cookie를 적용했다.
- [ ] 데이터 및 named volume 백업 절차를 준비했다.
- [ ] `docker compose down -v`의 데이터 삭제 영향을 이해했다.
- [ ] 이미지 업데이트 전에 변경 내역과 호환성을 검토했다.
