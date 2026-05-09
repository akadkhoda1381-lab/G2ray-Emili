#!/usr/bin/env bash
set -euo pipefail

port="${G2RAY_PORT:-443}"
runtime_dir="${G2RAY_RUNTIME_DIR:-/tmp/g2ray}"
config_dir="/etc/g2ray"
config_file="${config_dir}/config.json"
pid_file="${runtime_dir}/xray.pid"
heartbeat_pid_file="${runtime_dir}/heartbeat.pid"
default_uuid="${VLESS_DEFAULT_UUID:-550e8400-e29b-41d4-a716-446655440000}"

find_workspace_dir() {
  if [ -n "${G2RAY_WORKSPACE_DIR:-}" ] && [ -d "${G2RAY_WORKSPACE_DIR}" ]; then
    printf '%s\n' "${G2RAY_WORKSPACE_DIR}"
    return
  fi

  if [ -n "${GITHUB_WORKSPACE:-}" ] && [ -d "${GITHUB_WORKSPACE}" ]; then
    printf '%s\n' "${GITHUB_WORKSPACE}"
    return
  fi

  if [ -d /workspaces ]; then
    found="$(find /workspaces -mindepth 1 -maxdepth 1 -type d | head -n 1)"
    if [ -n "${found}" ]; then
      printf '%s\n' "${found}"
      return
    fi
  fi

  pwd
}

workspace_dir="$(find_workspace_dir)"
public_dir="${workspace_dir}/.g2ray"
log_file="${public_dir}/g2ray.log"
uuid_file="${public_dir}/uuid"
vless_file="${public_dir}/vless.txt"
metadata_file="${public_dir}/metadata.json"

mkdir -p "${runtime_dir}" "${config_dir}" "${public_dir}"
touch "${log_file}"

if [ -n "${SUDO_UID:-}" ] && [ -n "${SUDO_GID:-}" ]; then
  chown -R "${SUDO_UID}:${SUDO_GID}" "${public_dir}" || true
fi

log() {
  printf '[%s] %s\n' "$(date -Is)" "$*" | tee -a "${log_file}"
}

if [ -n "${VLESS_UUID:-}" ]; then
  uuid="${VLESS_UUID}"
  printf '%s\n' "${uuid}" > "${uuid_file}"
elif [ -f "${uuid_file}" ]; then
  uuid="$(tr -d '[:space:]' < "${uuid_file}")"
else
  uuid="${default_uuid}"
  printf '%s\n' "${uuid}" > "${uuid_file}"
fi

if ! printf '%s' "${uuid}" | grep -Eiq '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'; then
  log "Invalid VLESS UUID: ${uuid}"
  exit 1
fi

codespace_name="${CODESPACE_NAME:-}"
forward_domain="${GITHUB_CODESPACES_PORT_FORWARDING_DOMAIN:-app.github.dev}"

if [ -n "${VLESS_PUBLIC_HOST:-}" ]; then
  public_host="${VLESS_PUBLIC_HOST}"
elif [ -n "${codespace_name}" ]; then
  public_host="${codespace_name}-${port}.${forward_domain}"
else
  public_host="localhost"
fi

connect_host="${VLESS_CONNECT_HOST:-${VLESS_FRONT_IP:-${public_host}}}"
vless_path="${VLESS_PATH:-/}"
xhttp_mode="${XRAY_XHTTP_MODE:-packet-up}"
label="${VLESS_LABEL:-g2ray-${codespace_name:-local}}"
encoded_path="$(jq -nr --arg v "${vless_path}" '$v|@uri')"
encoded_label="$(jq -nr --arg v "${label}" '$v|@uri')"

cat > "${config_file}" <<EOF
{
  "log": {
    "access": "${runtime_dir}/access.log",
    "error": "${runtime_dir}/error.log",
    "loglevel": "${XRAY_LOG_LEVEL:-warning}"
  },
  "inbounds": [
    {
      "listen": "0.0.0.0",
      "port": ${port},
      "protocol": "vless",
      "settings": {
        "clients": [
          {
            "id": "${uuid}"
          }
        ],
        "decryption": "none"
      },
      "streamSettings": {
        "network": "xhttp",
        "xhttpSettings": {
          "mode": "${xhttp_mode}",
          "path": "${vless_path}"
        }
      }
    }
  ],
  "outbounds": [
    {
      "protocol": "freedom",
      "tag": "direct"
    }
  ]
}
EOF

vless_url="vless://${uuid}@${connect_host}:${port}?encryption=none&security=tls&type=xhttp&mode=${xhttp_mode}&path=${encoded_path}&sni=${public_host}&fp=chrome#${encoded_label}"
printf '%s\n' "${vless_url}" > "${vless_file}"

jq -n \
  --arg codespace_name "${codespace_name}" \
  --arg public_host "${public_host}" \
  --arg connect_host "${connect_host}" \
  --arg uuid "${uuid}" \
  --arg vless_path "${vless_path}" \
  --arg xhttp_mode "${xhttp_mode}" \
  --arg vless_url "${vless_url}" \
  --arg log_file "${log_file}" \
  '{
    codespace_name: $codespace_name,
    public_host: $public_host,
    connect_host: $connect_host,
    uuid: $uuid,
    path: $vless_path,
    xhttp_mode: $xhttp_mode,
    vless_url: $vless_url,
    log_file: $log_file,
    updated_at: now | todate
  }' > "${metadata_file}"

stop_pid_file() {
  local file="$1"
  local label="$2"

  if [ ! -f "${file}" ]; then
    return
  fi

  local pid
  pid="$(cat "${file}" 2>/dev/null || true)"
  if [ -n "${pid}" ] && kill -0 "${pid}" 2>/dev/null; then
    log "Stopping previous ${label} process ${pid}"
    kill "${pid}" 2>/dev/null || true
    sleep 1
  fi
  rm -f "${file}"
}

stop_pid_file "${heartbeat_pid_file}" "heartbeat"
stop_pid_file "${pid_file}" "xray"

if command -v gh >/dev/null 2>&1 && [ -n "${codespace_name}" ]; then
  if timeout 30 gh codespace ports visibility "${port}:public" -c "${codespace_name}" >> "${log_file}" 2>&1; then
    log "Port ${port} visibility set to public."
  else
    log "Could not set port ${port} visibility via gh. Codespaces may still apply devcontainer port settings."
  fi
fi

log "Starting Xray on 0.0.0.0:${port}"
nohup /usr/local/bin/xray run -c "${config_file}" >> "${log_file}" 2>&1 &
echo "$!" > "${pid_file}"
log "Xray pid: $(cat "${pid_file}")"
log "VLESS config: ${vless_url}"

heartbeat_seconds="${G2RAY_HEARTBEAT_SECONDS:-30}"
cat > "${runtime_dir}/heartbeat.sh" <<EOF
#!/usr/bin/env bash
while true; do
  state="stopped"
  if [ -f "${pid_file}" ] && kill -0 "\$(cat "${pid_file}")" 2>/dev/null; then
    state="running"
  fi
  printf '[%s] heartbeat state=%s codespace=%s port=${port}\\n' "\$(date -Is)" "\${state}" "${codespace_name:-local}"
  sleep "${heartbeat_seconds}"
done
EOF
chmod +x "${runtime_dir}/heartbeat.sh"
nohup "${runtime_dir}/heartbeat.sh" >> "${log_file}" 2>&1 &
echo "$!" > "${heartbeat_pid_file}"

if [ -n "${SUDO_UID:-}" ] && [ -n "${SUDO_GID:-}" ]; then
  chown -R "${SUDO_UID}:${SUDO_GID}" "${public_dir}" || true
fi

log "Startup complete. Runtime files are in ${public_dir}"
