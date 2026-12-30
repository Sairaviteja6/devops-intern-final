#!/usr/bin/env bash
set -euo pipefail

current_user="$(id -un)"
effective_uid="$(id -u)"
host_name="$(uname -n)"
kernel_release="$(uname -r)"
iso_date="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"

printf '=== Host System Information ===\n'
printf 'User / UID      : %s (UID: %s)\n' "${current_user}" "${effective_uid}"
printf 'Hostname        : %s\n' "${host_name}"
printf 'Kernel Release  : %s\n' "${kernel_release}"
printf 'System Date     : %s\n' "${iso_date}"

printf '\n=== Disk Usage ===\n'
df -h

printf '\n=== Memory Usage ===\n'
if command -v free >/dev/null 2>&1; then
  free -h
elif [ -r /proc/meminfo ]; then
  head -n 5 /proc/meminfo
else
  printf 'Memory statistics unavailable on this platform.\n'
fi

printf '\n=== Docker Daemon Status ===\n'
if ! command -v docker >/dev/null 2>&1; then
  printf 'docker CLI not found in PATH.\n'
elif docker info >/dev/null 2>&1; then
  docker_ver="$(docker version --format '{{.Server.Version}}' 2>/dev/null || printf 'unknown')"
  printf 'Docker daemon: active (Server version %s)\n' "${docker_ver}"
else
  printf 'Docker daemon: inactive or unreachable.\n'
fi
