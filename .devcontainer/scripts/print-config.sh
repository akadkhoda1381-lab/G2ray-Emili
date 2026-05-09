#!/usr/bin/env bash
set -euo pipefail

find_public_dir() {
  if [ -n "${G2RAY_PUBLIC_DIR:-}" ] && [ -d "${G2RAY_PUBLIC_DIR}" ]; then
    printf '%s\n' "${G2RAY_PUBLIC_DIR}"
    return
  fi

  if [ -d "${PWD}/.g2ray" ]; then
    printf '%s\n' "${PWD}/.g2ray"
    return
  fi

  if [ -d /workspaces ]; then
    found="$(find /workspaces -mindepth 2 -maxdepth 2 -type d -name .g2ray | head -n 1)"
    if [ -n "${found}" ]; then
      printf '%s\n' "${found}"
      return
    fi
  fi

  printf '%s\n' "${PWD}/.g2ray"
}

public_dir="$(find_public_dir)"
vless_file="${public_dir}/vless.txt"
metadata_file="${public_dir}/metadata.json"

if [ ! -f "${vless_file}" ]; then
  echo "No VLESS config found at ${vless_file}" >&2
  exit 1
fi

cat "${vless_file}"

if [ -f "${metadata_file}" ]; then
  echo
  jq . "${metadata_file}"
fi
