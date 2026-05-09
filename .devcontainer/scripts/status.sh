#!/usr/bin/env bash
set -euo pipefail

public_dir="${G2RAY_PUBLIC_DIR:-}"
if [ -z "${public_dir}" ] && [ -d "${PWD}/.g2ray" ]; then
  public_dir="${PWD}/.g2ray"
fi

if [ -z "${public_dir}" ] && [ -d /workspaces ]; then
  public_dir="$(find /workspaces -mindepth 2 -maxdepth 2 -type d -name .g2ray | head -n 1)"
fi

if [ -z "${public_dir}" ]; then
  public_dir="${PWD}/.g2ray"
fi

pid_file="${G2RAY_RUNTIME_DIR:-/tmp/g2ray}/xray.pid"
log_file="${public_dir}/g2ray.log"

state="stopped"
if [ -f "${pid_file}" ] && kill -0 "$(cat "${pid_file}")" 2>/dev/null; then
  state="running"
fi

echo "state=${state}"
echo "public_dir=${public_dir}"

if [ -f "${public_dir}/vless.txt" ]; then
  echo
  echo "vless:"
  cat "${public_dir}/vless.txt"
fi

if [ -f "${log_file}" ]; then
  echo
  echo "recent log:"
  tail -n 40 "${log_file}"
fi
