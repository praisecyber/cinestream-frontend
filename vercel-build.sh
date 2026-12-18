#!/usr/bin/env bash
set -euo pipefail

flutter_version="${FLUTTER_VERSION:-3.50.3}"
cache_root="${XDG_CACHE_HOME:-$HOME/.cache}/cinestream-flutter"
flutter_bin="$cache_root/flutter/bin/flutter"

if [[ ! -x "$flutter_bin" ]]; then
  mkdir -p "$cache_root"
  archive="$cache_root/flutter_linux_${flutter_version}-stable.tar.xz"
  curl --fail --location --retry 3 \
    "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${flutter_version}-stable.tar.xz" \
    --output "$archive"
  tar -xf "$archive" -C "$cache_root"
  rm -f "$archive"
fi

# Vercel builds may run as root while the cached Flutter SDK has another owner.
git config --global --add safe.directory "$cache_root/flutter"

"$flutter_bin" config --no-analytics --enable-web
"$flutter_bin" pub get
API_BASE_URL="${API_BASE_URL:-https://cinestream-backend-1-u604.onrender.com}"
if [[ -n "${API_BASE_URL:-}" ]]; then
  if [[ "$API_BASE_URL" != https://* ]]; then
    echo "API_BASE_URL must use HTTPS for a deployed site." >&2
    exit 1
  fi
  "$flutter_bin" build web --release --dart-define="API_BASE_URL=$API_BASE_URL"
else
  echo "API_BASE_URL is not set; the site will build but API calls will use the local default."
  "$flutter_bin" build web --release
fi
