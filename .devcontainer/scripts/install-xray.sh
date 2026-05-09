#!/usr/bin/env bash
set -euo pipefail

version="${1:-latest}"

case "$(uname -m)" in
  x86_64|amd64)
    asset_arch="64"
    ;;
  aarch64|arm64)
    asset_arch="arm64-v8a"
    ;;
  armv7l|armhf)
    asset_arch="arm32-v7a"
    ;;
  *)
    echo "Unsupported CPU architecture: $(uname -m)" >&2
    exit 1
    ;;
esac

if [ "${version}" = "latest" ]; then
  version="$(curl -fsSL https://api.github.com/repos/XTLS/Xray-core/releases/latest | jq -r '.tag_name')"
fi

if [ -z "${version}" ] || [ "${version}" = "null" ]; then
  echo "Could not resolve Xray version." >&2
  exit 1
fi

tmp_dir="$(mktemp -d)"
trap 'rm -rf "${tmp_dir}"' EXIT

url="${XRAY_DOWNLOAD_URL:-https://github.com/XTLS/Xray-core/releases/download/${version}/Xray-linux-${asset_arch}.zip}"

echo "Installing Xray ${version} from ${url}"
curl -fsSL "${url}" -o "${tmp_dir}/xray.zip"
unzip -q "${tmp_dir}/xray.zip" -d "${tmp_dir}/xray"

install -m 0755 "${tmp_dir}/xray/xray" /usr/local/bin/xray
install -d /usr/local/share/xray

for data_file in geoip.dat geosite.dat; do
  if [ -f "${tmp_dir}/xray/${data_file}" ]; then
    install -m 0644 "${tmp_dir}/xray/${data_file}" "/usr/local/share/xray/${data_file}"
  fi
done

echo "Xray installed: $(/usr/local/bin/xray version | head -n 1)"
