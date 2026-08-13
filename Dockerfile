# LibreChat Docker image (v0.8.7)
#
# 이 파일은 LibreChat을 실행할 Docker 이미지를 만드는 설명서입니다.
# Docker는 위에서 아래 순서로 명령을 실행하며, 각 명령의 결과를 재사용 가능한
# "레이어(layer)"로 저장합니다. 이 파일을 수정해도 애플리케이션 코드 자체가
# 바뀌는 것은 아니며, `docker build`를 다시 해야 새 이미지에 반영됩니다.
#
# 주요 명령 요약:
# - FROM: 이미지의 출발점이 될 운영체제와 런타임을 선택합니다.
# - RUN: 이미지를 만드는 동안 명령을 한 번 실행합니다.
# - COPY: 호스트(현재 저장소)의 파일을 이미지 안으로 복사합니다.
# - ARG: 이미지를 빌드할 때만 사용하는 설정값입니다.
# - ENV: 만들어진 이미지와 실행 중인 컨테이너에서 사용할 환경변수입니다.
# - CMD: 이미지로 컨테이너를 시작할 때 실행할 기본 명령입니다.

# Node.js 24가 설치된 경량 Alpine Linux 이미지를 기반으로 사용합니다.
# `AS node`는 이 빌드 단계를 node라는 이름으로 부르겠다는 뜻입니다.
FROM node:24.16.0-alpine AS node

# Alpine Linux의 기존 패키지를 업데이트하고 LibreChat에 필요한 도구를 설치합니다.
# --no-cache는 패키지 목록 캐시를 이미지에 남기지 않아 이미지 크기를 줄입니다.
RUN apk upgrade --no-cache
# jemalloc은 기본 메모리 할당기 대신 사용하여 장시간 실행 시 메모리 사용을
# 더 안정적으로 관리하는 데 도움을 줍니다.
RUN apk add --no-cache jemalloc
# Python 기반 MCP 도구를 실행하거나 설치할 때 필요한 Python, pip, uv를 설치합니다.
RUN apk add --no-cache python3 py3-pip uv

# Node.js를 포함한 동적 링크 프로그램이 jemalloc을 우선 사용하도록 지정합니다.
ENV LD_PRELOAD=/usr/lib/libjemalloc.so.2

# 확장 MCP 지원에 사용할 uv/uvx 실행 파일을 공식 uv 이미지에서 복사합니다.
# `--from=...`은 현재 저장소가 아니라 다른 이미지에서 파일을 가져온다는 뜻입니다.
# apk로 설치한 uv가 있더라도 여기서 지정 버전(0.9.5)의 실행 파일로 맞춥니다.
COPY --from=ghcr.io/astral-sh/uv:0.9.5-python3.12-alpine /usr/local/bin/uv /usr/local/bin/uvx /bin/
# 복사가 정상적으로 되었는지 빌드 중 버전을 출력하여 확인합니다.
RUN uv --version

# 빌드 시 `docker build --build-arg 이름=값`으로 덮어쓸 수 있는 설정입니다.
# 프런트엔드 빌드에 허용할 Node.js 힙 메모리의 기본 최댓값은 6144MB입니다.
ARG NODE_MAX_OLD_SPACE_SIZE=6144
# npm 의존성 설치 1회당 제한 시간(초)과 최대 시도 횟수입니다.
ARG NPM_CI_TIMEOUT_SECONDS=1500
ARG NPM_CI_ATTEMPTS=2

# 애플리케이션 디렉터리를 만들고, 비관리자 node 사용자가 소유하게 합니다.
RUN mkdir -p /app && chown node:node /app
# 이후 RUN, COPY, CMD 명령의 기본 작업 경로를 /app으로 설정합니다.
WORKDIR /app

# 보안을 위해 이후 빌드 명령을 root가 아닌 node 사용자 권한으로 실행합니다.
USER node

# 먼저 패키지 목록 파일만 복사합니다. 소스 코드보다 먼저 복사하면 코드만 바뀐 경우
# Docker가 npm 의존성 설치 레이어를 캐시에서 재사용하여 빌드 시간을 줄일 수 있습니다.
# `--chown=node:node`는 복사된 파일의 소유자와 그룹을 node로 지정합니다.
COPY --chown=node:node package.json package-lock.json ./
# LibreChat은 여러 npm workspace로 구성되므로 각 workspace의 package.json도
# npm ci 전에 같은 디렉터리 구조로 복사해야 합니다.
COPY --chown=node:node api/package.json ./api/package.json
COPY --chown=node:node client/package.json ./client/package.json
COPY --chown=node:node packages/data-provider/package.json ./packages/data-provider/package.json
COPY --chown=node:node packages/data-schemas/package.json ./packages/data-schemas/package.json
COPY --chown=node:node packages/api/package.json ./packages/api/package.json

# 하나의 RUN 안에서 초기 파일/디렉터리를 준비하고 npm 의존성을 설치합니다.
# 명령 끝의 `\`와 `;`는 다음 줄의 셸 명령을 같은 Docker 레이어에서 계속 실행한다는
# 뜻입니다. 중간 명령이 실패하면 빌드도 실패합니다(명시적으로 허용한 경우 제외).
RUN \
    # 기본값이 없는 .env도 컨테이너 실행 시 파일로 마운트할 수 있도록 빈 파일을 만듭니다.
    touch .env ; \
    # 실행 중 이미지, 로그, 업로드, 스킬, 데이터 볼륨이 연결될 경로를 미리 만듭니다.
    mkdir -p /app/client/public/images /app/logs /app/uploads /app/skill /app/data ; \
    # sticky bit(1777): 누구나 /app/data에 쓸 수 있지만 다른 사용자의 파일은
    # 함부로 삭제하지 못하게 합니다. 임시/공유 데이터 디렉터리에 흔히 쓰는 권한입니다.
    chmod 1777 /app/data ; \
    # 네트워크가 느리거나 일시적으로 끊겨도 npm 다운로드가 쉽게 실패하지 않도록
    # npm 자체의 재시도 횟수와 대기 시간을 설정합니다(시간 단위는 밀리초).
    npm config set fetch-retry-maxtimeout 600000 ; \
    npm config set fetch-retries 5 ; \
    npm config set fetch-retry-mintimeout 15000 ; \
    # package-lock.json에 고정된 버전 그대로 모든 빌드 의존성을 설치합니다.
    # 제한 시간 내 성공하지 못하면 캐시를 비우고 10초 후 지정 횟수만큼 재시도합니다.
    # `--no-audit`은 설치 중 보안 감사 네트워크 요청을 생략합니다.
    attempt=1 ; \
    until timeout "$NPM_CI_TIMEOUT_SECONDS" npm ci --no-audit ; do \
        status=$? ; \
        if [ "$attempt" -ge "$NPM_CI_ATTEMPTS" ]; then \
            exit "$status" ; \
        fi ; \
        echo "npm ci --no-audit failed with exit code $status; retrying attempt $((attempt + 1))/$NPM_CI_ATTEMPTS" ; \
        attempt=$((attempt + 1)) ; \
        npm cache clean --force || true ; \
        sleep 10 ; \
    done

# 의존성을 설치한 뒤 나머지 소스 코드를 /app으로 복사합니다.
# 실제로 제외할 파일은 저장소의 .dockerignore가 결정합니다.
COPY --chown=node:node . .

# 브라우저에서 사용할 React 프런트엔드를 빌드합니다.
# NODE_OPTIONS는 이 명령에서만 Node.js 힙 한도를 적용합니다.
# 빌드가 끝나면 개발 전용 의존성을 제거하고 npm 캐시도 삭제해 최종 이미지 크기를
# 줄입니다. 세 명령 중 하나라도 실패하면 이미지 빌드가 중단됩니다.
RUN \
    NODE_OPTIONS="--max-old-space-size=${NODE_MAX_OLD_SPACE_SIZE}" npm run frontend; \
    npm prune --production; \
    npm cache clean --force

# 선택적인 빌드 정보입니다. 값이 있으면 설정(Settings) > 정보(About)에 표시되어
# 어떤 소스 버전으로 만든 이미지인지 확인할 때 사용됩니다.
# 자주 바뀌는 커밋/날짜 값을 무거운 설치와 빌드 단계 뒤에 선언하여, 이 값만 바뀔 때
# 앞의 Docker 캐시가 무효화되는 것을 막습니다.
# 값을 주지 않으면 백엔드는 먼저 이미지 안의 .git 정보 사용을 시도하고,
# 그것도 없으면 빈 값으로 처리합니다.
ARG BUILD_COMMIT=
ARG BUILD_BRANCH=
ARG BUILD_DATE=
# ARG는 빌드 중에만 존재하므로, 실행 중인 컨테이너에서도 읽을 수 있게 ENV로 옮깁니다.
ENV BUILD_COMMIT=${BUILD_COMMIT}
ENV BUILD_BRANCH=${BUILD_BRANCH}
ENV BUILD_DATE=${BUILD_DATE}

# LibreChat 백엔드가 3080번 포트를 사용한다는 문서 역할을 합니다.
# EXPOSE만으로 호스트에 포트가 공개되지는 않으며, 실행할 때 `-p 3080:3080` 같은
# 포트 매핑이 필요합니다(Docker Compose를 쓰면 compose 파일에서 설정할 수 있습니다).
EXPOSE 3080
# 컨테이너 외부에서 들어오는 요청도 받도록 모든 네트워크 인터페이스에 바인딩합니다.
ENV HOST=0.0.0.0
# 컨테이너가 시작될 때 실행할 기본 명령입니다. npm 스크립트가 LibreChat 백엔드를
# 시작하며, 이 프로세스가 종료되면 컨테이너도 종료됩니다.
CMD ["npm", "run", "backend"]

# 아래는 프런트엔드를 nginx로 별도 제공할 때 참고할 수 있는 선택 예시입니다.
# 모두 주석 처리되어 있으므로 현재 이미지 빌드에는 아무 영향이 없습니다.
# 사용하려면 배포 구조와 라우팅 설정을 이해한 뒤 주석을 해제해야 합니다.
# FROM nginx:stable-alpine AS nginx-client
# WORKDIR /usr/share/nginx/html
# 위에서 node라고 이름 붙인 빌드 단계의 프런트엔드 결과물만 nginx 경로로 복사합니다.
# COPY --from=node /app/client/dist /usr/share/nginx/html
# COPY client/nginx.conf /etc/nginx/conf.d/default.conf
# nginx를 포그라운드로 실행해야 컨테이너가 계속 실행 상태를 유지합니다.
# ENTRYPOINT ["nginx", "-g", "daemon off;"]
