# shellcheck shell=bash
# Sourced by the tests. A test runs one tezbox container, which is removed at the end.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

IMAGE=${TEZBOX_IMAGE:-tezbox}
PROTOCOL=${TEZBOX_PROTOCOL:-U}
C=tezbox-test-$(basename "$0" .sh)-$PROTOCOL
TMP=$(mktemp -d)

cleanup() {
    code=$?
    if [ $code -ne 0 ]; then
        docker logs --tail 100 "$C" || true
        docker cp "$C:/ascend/logs" "$TMP/logs" && tail -n 100 "$TMP"/logs/*/*.log || true
        echo "$C FAILED"
    fi
    docker rm -f "$C" >/dev/null 2>&1 || true
    rm -rf "$TMP"
    exit $code
}
trap cleanup EXIT

step() { echo "[${SECONDS}s] $*"; }

# wait_for <seconds> <command...>: repeats the command until it succeeds, fails early if the container exits
wait_for() {
    local deadline=$((SECONDS + $1)) actual=
    shift
    until "$@"; do
        if [ $SECONDS -ge $deadline ]; then
            echo "timed out: $*${actual:+ (last value: $actual)}" >&2
            return 1
        fi
        if [ "$(docker inspect -f '{{.State.Running}}' "$C")" != true ]; then
            echo "container exited, was waiting for: $*" >&2
            return 1
        fi
        sleep 2
    done
}

# is <expected> <command...>: compares the output of the command
is() { actual=$("${@:2}") && [ "$actual" = "$1" ]; }

client() { docker exec -e TEZOS_CLIENT_UNSAFE_DISABLE_DISCLAIMER=yes "$C" octez-client "$@"; }
# rpc <port/path> [curl options...]
rpc() { docker exec "$C" curl -sf "http://127.0.0.1:$1" "${@:2}"; }
level() { rpc "${1:-8732}/chains/main/blocks/head/header" | jq -e .level; }
is_above() { [ "$(level)" -gt "$1" ]; }

# waits until the initialization is over and new blocks are baked
wait_ready() {
    wait_for 300 docker exec "$C" test -f /tezbox/context/data/tezbox-initialized
    wait_for 120 level >/dev/null
    wait_for 120 is_above "$(level)"
}

# start <docker run arguments...>
start() {
    docker rm -f "$C" >/dev/null 2>&1 || true
    docker run -d --name "$C" "$@" >/dev/null
    wait_ready
    step "tezbox is baking"
}
