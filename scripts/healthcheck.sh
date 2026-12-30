#!/usr/bin/env bash
set -euo pipefail

TARGET_URL="${1:-http://localhost:8080}"

if ! command -v curl >/dev/null 2>&1; then
  printf 'FAIL: curl is required but not installed.\n' >&2
  exit 1
fi

curl_exit=0
http_code="$(curl -sS -o /dev/null -w '%{http_code}' --connect-timeout 5 --max-time 10 "${TARGET_URL}")" || curl_exit=$?

if [ "${curl_exit}" -ne 0 ]; then
  printf 'FAIL: Request to %s failed (curl exit code %s).\n' "${TARGET_URL}" "${curl_exit}" >&2
  exit 1
fi

if [ "${http_code}" != "200" ]; then
  printf 'FAIL: %s returned HTTP %s (expected 200).\n' "${TARGET_URL}" "${http_code}" >&2
  exit 1
fi

printf 'OK: %s returned HTTP %s.\n' "${TARGET_URL}" "${http_code}"
exit 0
