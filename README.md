# containers-pub

[![publish-base-images](../../actions/workflows/publish-base-images.yml/badge.svg)](../../actions/workflows/publish-base-images.yml)

GHCR 재사용형 CI 베이스 이미지 배포 저장소.

## 이미지 구성

관리 대상 이미지.

| 이미지 | 플랫폼 | 정의 | 워크플로 |
|---|---|---|---|
| `base-ubuntu-apt-brew` | amd64 | `docker/ubuntu-apt-brew/Dockerfile` | `publish-base-images.yml` |
| `base-dev-cli` | amd64, arm64 | `docker/dev-tools/Dockerfile` (`target=dev-cli`) | `publish-dev-images.yml` |
| `nfs-server` | amd64, arm64 | `docker/nfs-server/` | `publish-nfs-server.yml` |
| `base-desk` | amd64 | `docker/dev-tools/Dockerfile` (`target=desk`, `BASE=webtop@sha256`) | `publish-dev-images.yml` |

### base-dev-cli / base-desk

- 공통 도구층(`tools`): git, gh, tmux, jq, ripgrep, fd, build-essential, python3, Node 24, uv, 그리고 버전을 고정한 agent CLI(`paseo`, `claude`, `codex`, `opencode`). 이미지 안에서는 자동 업데이트를 끈다. 버전을 올릴 때는 build arg를 바꾼다.
- `base-dev-cli`: Ubuntu 24.04, UID 1000 `dev` 사용자로 동작하는 headless agent 박스.
- `base-desk`: linuxserver webtop(XFCE, Selkies) 위에 도구층, 한글 입력(fcitx5-hangul), CJK 폰트를 얹는다. Google Chrome과 Microsoft Edge를 컨테이너용 플래그와 함께 넣는다. 외관은 `desk-look` 자동 시작이 사용자마다 한 번만 적용한다(Yaru-dark, 얇은 위쪽 바, 왼쪽 plank dock). 적용 전 `~/.config/xfce4`를 백업하고, 그 뒤 사용자가 바꾼 설정은 덮어쓰지 않는다. `DESK_LOOK=off`이면 적용하지 않는다. s6 `svc-paseo`는 `PASEO_ENABLE=true`와 `/run/secrets/paseo_pw`가 있을 때만 `paseo daemon run`을 `abc`(UID 1000, HOME=/config) 사용자로 띄운다. 기본 바인딩은 `127.0.0.1:6767`이다. s6 `svc-tailscale`은 `TS_ENABLE=true`일 때 컨테이너 안에서 tailscaled를 띄워 데스크톱을 독립된 tailnet 기기(`TS_HOSTNAME`, `TS_TAGS`)로 붙인다. 상태는 `/config/.tailscale`(root 전용)에 있어 `/config`를 옮기면 같은 기기로 이어진다. `/dev/net/tun`과 `NET_ADMIN`이 있으면 커널 TUN, 없으면 userspace 모드다. 인증 키(`TS_AUTHKEY_FILE`)는 첫 로그인에만 쓰고, `TS_SERVE_HTTPS`로 지정한 포트를 443 HTTPS로 연다. `monospace`는 `/etc/fonts/local.conf`로 고정폭(Ubuntu Mono + Noto Sans Mono CJK KR)에 묶는다.
- 개인 설정(dotfiles), 토큰, 내부 주소는 넣지 않는다. 그런 것은 private 하위 이미지나 런타임 마운트로 넣는다.
- 태그: `:latest`, `:YYYYMMDD`, `:sha-<7>`. 하위 이미지는 `@sha256` digest로 고정한다.

### base-ubuntu-apt-brew

- Ubuntu 24.04 기반
- `apt-get update` 수행 후 Homebrew 설치에 필요한 최소 패키지 설치
  - `ca-certificates`, `curl`, `git`, `build-essential`, `procps`, `file`
- non-root `linuxbrew` 사용자 생성 및 Homebrew 설치

## 태그 정책

- `ghcr.io/<owner>/base-ubuntu-apt-brew:24.04`
- `ghcr.io/<owner>/base-ubuntu-apt-brew:24.04-YYYYMMDD`

- `24.04`: 롤링 태그
- `24.04-YYYYMMDD`: 고정 태그

## 배포 워크플로

워크플로 파일: `.github/workflows/publish-base-images.yml`

트리거 조건.

- 수동 실행(`workflow_dispatch`)
- 매월 1일 UTC 03:00 스케줄 실행
- `main` 브랜치 대상 아래 파일 변경 포함 push
  - `.github/workflows/publish-base-images.yml`
  - `docker/ubuntu-apt-brew/Dockerfile`

## 로컬 빌드/테스트

Docker 설치 환경 기준:

```bash
./scripts/local-build-test.sh
```

검증 항목.

- `apt-get --version`
- `git --version`
- `curl --version`
- `brew --version`

## 커스터마이징

- Dockerfile:
  - `docker/ubuntu-apt-brew/Dockerfile`
- 로컬 점검 스크립트:
  - `scripts/local-build-test.sh`

### nfs-server

NFSv4 전용 서버다. 호스트 커널 nfsd를 쓰므로 `privileged`와 `network_mode: host`로 실행한다. `/etc/exports`는 바인드 마운트로 넣고, `NFS_ALLOW`에 허용 IP를, `FW_EXTRA_TCP`에 같은 허용 목록으로 지킬 추가 포트를 준다. 시작할 때 자기 전용 nftables 테이블 `inet homelab_nfs`를 만들고, 종료할 때 export 해제 → nfsd 0 → 테이블 삭제 순으로 정리한다. lease와 grace는 15초다.
