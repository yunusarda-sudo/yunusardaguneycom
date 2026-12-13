#!/usr/bin/env bash
# Build a linux/arm64 image locally and deploy it to the Raspberry Pi with a health-checked swap.
set -Eeuo pipefail

readonly APP_NAME="yunusardaguneycom"
readonly APP_PORT="3005"

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel)"

DRY_RUN=0
ALLOW_DIRTY=0
TAG=""
PI_HOST="${PI_HOST:-arda-codex-pi}"

die() { printf 'error: %s\n' "$*" >&2; exit 1; }
log() { printf '%s\n' "$*"; }

usage() {
  cat <<EOF
Usage: $(basename -- "$0") [options]

Builds localhost/${APP_NAME}:<tag> for linux/arm64, streams it to the Pi and
swaps the running container with a health-checked rollback.

Options:
  --dry-run       Print the build, stream and remote commands; run nothing
  --allow-dirty   Allow deploying with uncommitted changes in the working tree
  --tag <tag>     Image tag (default: short git commit hash)
  --host <host>   SSH host of the Pi (default: \$PI_HOST or arda-codex-pi)
  -h, --help      Show this help

Environment:
  CONTAINER_CLI   Force "docker" or "podman"
  PI_HOST         Default SSH host
EOF
}

while (($#)); do
  case "$1" in
    --dry-run) DRY_RUN=1 ;;
    --allow-dirty) ALLOW_DIRTY=1 ;;
    --tag) (($# >= 2)) || die "--tag needs a value"; TAG="$2"; shift ;;
    --host) (($# >= 2)) || die "--host needs a value"; PI_HOST="$2"; shift ;;
    -h|--help) usage; exit 0 ;;
    *) die "unknown option: $1 (see --help)" ;;
  esac
  shift
done

TAG="${TAG:-$(git -C "$REPO_ROOT" rev-parse --short=7 HEAD)}"
[[ "$TAG" =~ ^[A-Za-z0-9._-]+$ ]] || die "invalid tag: $TAG"
[[ "$PI_HOST" != -* ]] || die "invalid host: $PI_HOST"

if [[ -n "$(git -C "$REPO_ROOT" status --porcelain)" ]]; then
  ((ALLOW_DIRTY)) || die "working tree has uncommitted changes (commit or stash, or pass --allow-dirty)"
  log "warning: deploying a dirty working tree; the image contains uncommitted changes"
fi

CLI="${CONTAINER_CLI:-}"
if [[ -z "$CLI" ]]; then
  if docker info >/dev/null 2>&1; then
    CLI=docker
  elif podman info >/dev/null 2>&1; then
    CLI=podman
  elif ((DRY_RUN)); then
    CLI=docker
    log "note: no container engine is running; dry-run shows docker commands"
  else
    die "no running container engine: start Docker Desktop or run 'podman machine start'"
  fi
fi
case "$CLI" in
  docker|podman) ;;
  *) die "CONTAINER_CLI must be docker or podman, got: $CLI" ;;
esac

TARGET_IMG="localhost/${APP_NAME}:${TAG}"

# Runs on the Pi via bash -c. Must not contain single quotes.
REMOTE_SCRIPT='set -Eeuo pipefail
TMP=$(mktemp /tmp/yag-img.XXXXXX)
trap "rm -f $TMP" EXIT
cat > "$TMP"
wpodman() { (cd / && sudo -n -u webapps env XDG_RUNTIME_DIR=/run/user/1002 podman "$@"); }
gunzip -c "$TMP" | wpodman load
if wpodman container exists yunusardaguneycom; then
  wpodman stop yunusardaguneycom >/dev/null 2>&1 || true
  wpodman rm -f yunusardaguneycom-prev >/dev/null 2>&1 || true
  wpodman rename yunusardaguneycom yunusardaguneycom-prev
fi
ok=0
if wpodman run -d --name yunusardaguneycom --restart=always -p 127.0.0.1:3005:3005 "$TARGET_IMG" >/dev/null; then
  for _ in $(seq 1 30); do
    ok=1
    for path in / /robots.txt /sitemap.xml; do
      code="$(curl -s -o /dev/null -w "%{http_code}" --max-time 5 "http://127.0.0.1:3005$path" || true)"
      [ "$code" = "200" ] || ok=0
    done
    if [ "$ok" = "1" ]; then break; fi
    sleep 2
  done
fi
if [ "$ok" != "1" ]; then
  echo "health check failed, rolling back" >&2
  wpodman rm -f yunusardaguneycom >/dev/null 2>&1 || true
  if wpodman container exists yunusardaguneycom-prev; then
    wpodman rename yunusardaguneycom-prev yunusardaguneycom
    wpodman start yunusardaguneycom >/dev/null
  fi
  exit 1
fi
if wpodman container exists yunusardaguneycom-prev; then
  wpodman rm -f yunusardaguneycom-prev >/dev/null
fi
echo "RUNNING_IMAGE=$TARGET_IMG"'

BUILD_TEXT="$CLI build --platform linux/arm64 -t $TARGET_IMG $REPO_ROOT"
STREAM_TEXT="$CLI save $TARGET_IMG | gzip -1 | ssh -o BatchMode=yes -o ConnectTimeout=15 $PI_HOST \"TARGET_IMG=$TARGET_IMG bash -c '<remote script below>'\""

if ((DRY_RUN)); then
  log "[dry-run] build:"
  log "  $BUILD_TEXT"
  log "[dry-run] stream and remote swap:"
  log "  $STREAM_TEXT"
  log "[dry-run] remote script:"
  printf '%s\n' "$REMOTE_SCRIPT" | sed 's/^/  /'
  log "[dry-run] nothing was executed"
  exit 0
fi

log "==> build $TARGET_IMG (linux/arm64)"
"$CLI" build --platform linux/arm64 -t "$TARGET_IMG" "$REPO_ROOT"

log "==> stream $TARGET_IMG to $PI_HOST and swap container"
"$CLI" save "$TARGET_IMG" | gzip -1 | ssh -o BatchMode=yes -o ConnectTimeout=15 "$PI_HOST" "TARGET_IMG=$TARGET_IMG bash -c '$REMOTE_SCRIPT'"
