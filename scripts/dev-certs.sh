#!/usr/bin/env bash
# Generate local TLS certificates for development.
#
# Uses mkcert when it is installed and can trust its CA. Otherwise it creates a
# small local CA with openssl and imports it into the NSS databases used by
# Chrome/Chromium, Firefox and LibreWolf. When the host has no certutil, the import runs in
# the project's nginx image, so neither sudo nor extra host packages are needed.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$ROOT/certs"
CA_NAME="Transcendence Local Dev CA"
FORCE="${1:-}"

mkdir -p "$OUT"

dev_ips=(127.0.0.1 ::1)
if command -v ip >/dev/null 2>&1; then
  while read -r address; do
    dev_ips+=("$address")
  done < <(ip -o addr show up scope global | awk '{split($4, a, "/"); print a[1]}')
elif command -v ifconfig >/dev/null 2>&1; then
  while read -r address; do
    dev_ips+=("$address")
  done < <(ifconfig | awk '$1 == "inet" || ($1 == "inet6" && $2 !~ /%/) {print $2}')
fi

need_generate=0
if [[ "$FORCE" == "--force" || "$FORCE" == "-f" ]]; then
  need_generate=1
elif [[ ! -f "$OUT/localhost.pem" || ! -f "$OUT/localhost-key.pem" ]]; then
  need_generate=1
else
  for address in "${dev_ips[@]}"; do
    if ! openssl verify -partial_chain -trusted "$OUT/localhost.pem" -verify_ip "$address" "$OUT/localhost.pem" >/dev/null 2>&1; then
      need_generate=1
      break
    fi
  done
fi

if (( need_generate )); then
  use_mkcert=0
  if command -v mkcert >/dev/null 2>&1; then
    echo "Generating development certificates with mkcert..."
    if mkcert -install; then
      use_mkcert=1
    else
      echo "mkcert could not install its CA, falling back to openssl."
    fi
  fi

  if (( use_mkcert )); then
    mkcert \
      -cert-file "$OUT/localhost.pem" \
      -key-file "$OUT/localhost-key.pem" \
      localhost "${dev_ips[@]}"
  else
    echo "Generating development certificates with openssl..."
    # Keep the trusted CA when the machine changes networks.
    if [[ ! -s "$OUT/local-ca.pem" || ! -s "$OUT/local-ca-key.pem" ]] || ! openssl x509 -in "$OUT/local-ca.pem" -checkend 86400 -noout >/dev/null; then
      openssl req -x509 -newkey rsa:2048 -sha256 -days 3650 -nodes \
        -keyout "$OUT/local-ca-key.pem" \
        -out "$OUT/local-ca.pem" \
        -subj "/CN=$CA_NAME" \
        -addext "basicConstraints=critical,CA:TRUE" \
        -addext "subjectKeyIdentifier=hash" \
        -addext "keyUsage=critical,keyCertSign,cRLSign" \
        >/dev/null 2>&1
    fi

    # Leaf certificate for the dev hostnames.
    openssl req -newkey rsa:2048 -sha256 -nodes \
      -keyout "$OUT/localhost-key.pem" \
      -out "$OUT/localhost.csr" \
      -subj "/CN=localhost" \
      >/dev/null 2>&1

    ip_sans=$(printf ',IP:%s' "${dev_ips[@]}")
    cat > "$OUT/localhost.ext" <<EOF
basicConstraints=critical,CA:FALSE
authorityKeyIdentifier=keyid,issuer
subjectKeyIdentifier=hash
keyUsage=critical,digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=DNS:localhost${ip_sans}
EOF

    openssl x509 -req \
      -in "$OUT/localhost.csr" \
      -CA "$OUT/local-ca.pem" \
      -CAkey "$OUT/local-ca-key.pem" \
      -CAcreateserial \
      -out "$OUT/localhost.pem" \
      -days 825 \
      -sha256 \
      -extfile "$OUT/localhost.ext" \
      >/dev/null 2>&1

    rm -f "$OUT/localhost.csr" "$OUT/localhost.ext"
  fi

  chmod 644 "$OUT"/*.pem 2>/dev/null || true
  chmod 600 "$OUT"/*-key.pem 2>/dev/null || true
fi

# A cached leaf can come from either generator. Only import its signing CA.
CA_FILE=""
if [[ -f "$OUT/local-ca.pem" ]] && openssl verify -trusted "$OUT/local-ca.pem" "$OUT/localhost.pem" >/dev/null 2>&1; then
  CA_FILE="$OUT/local-ca.pem"
elif command -v mkcert >/dev/null 2>&1 && mkcert_root=$(mkcert -CAROOT); then
  if [[ -f "$mkcert_root/rootCA.pem" ]] && openssl verify -trusted "$mkcert_root/rootCA.pem" "$OUT/localhost.pem" >/dev/null 2>&1; then
    CA_FILE="$mkcert_root/rootCA.pem"
    CA_NAME="$CA_NAME (mkcert)"
  fi
fi

# Use each browser's registered profiles, including profiles outside the
# standard directory. Older installations may only have profile directories.
nss_dbs=("$HOME/.pki/nssdb")
add_profile_db() {
  local profile="$1" existing
  [[ -f "$profile/cert9.db" ]] || return 0
  for existing in "${nss_dbs[@]}"; do
    [[ "$existing" -ef "$profile" ]] && return 0
  done
  nss_dbs+=("$profile")
}

config_dir="${XDG_CONFIG_HOME:-$HOME/.config}"
firefox_flatpak="$HOME/.var/app/org.mozilla.firefox"
librewolf_flatpak="$HOME/.var/app/io.gitlab.librewolf-community"
for root in "$config_dir/mozilla/firefox" "$HOME/.mozilla/firefox" \
            "$config_dir/librewolf/librewolf" "$HOME/.librewolf" \
            "$firefox_flatpak/config/mozilla/firefox" "$firefox_flatpak/.mozilla/firefox" \
            "$librewolf_flatpak/config/librewolf/librewolf" "$librewolf_flatpak/.librewolf" \
            "$HOME/snap/firefox/common/.mozilla/firefox"; do
  [[ -d "$root" ]] || continue
  if [[ -f "$root/profiles.ini" ]]; then
    while IFS= read -r path; do
      [[ -n "$path" ]] || continue
      [[ "$path" = /* ]] || path="$root/$path"
      add_profile_db "$path"
    done < <(awk '
      /^\[/ { profile = ($0 ~ /^\[Profile[0-9]+\]/) }
      profile && /^Path=/ { sub(/^Path=/, ""); sub(/\r$/, ""); print }
    ' "$root/profiles.ini")
  else
    for profile in "$root"/*/; do
      add_profile_db "${profile%/}"
    done
  fi
done

# Run the same NSS operations on the host or inside the fallback container.
import_nss_databases() {
  "$@" <<'NSS_IMPORT'
name=$1
ca=$2
expected=$(tr -d '[:space:]' < "$ca") || exit 1
shift 2
failed=0
for db do
  if [ ! -f "$db/cert9.db" ] && ! certutil -d "sql:$db" -N --empty-password </dev/null; then
    echo "Could not initialize NSS database: $db" >&2
    failed=1
    continue
  fi
  # Remove a stale project certificate before reusing its nickname.
  current=$(certutil -d "sql:$db" -L -n "$name" -a </dev/null 2>/dev/null | tr -d '[:space:]')
  if [ -n "$current" ] && [ "$current" != "$expected" ]; then
    if ! certutil -d "sql:$db" -D -n "$name" </dev/null; then
      echo "Could not replace the old dev CA in $db" >&2
      failed=1
      continue
    fi
  fi
  if certutil -d "sql:$db" -A -t 'C,,' -n "$name" -i "$ca" </dev/null; then
    echo "Trusted the dev CA in $db"
  else
    echo "Could not trust the dev CA in $db" >&2
    failed=1
  fi
done
exit "$failed"
NSS_IMPORT
}

trusted=0
if [[ -n "$CA_FILE" ]]; then
  mkdir -p "${nss_dbs[0]}"
  if (( ${#nss_dbs[@]} == 1 )); then
    echo "No initialized Firefox or LibreWolf profile found. Run make certs after opening the browser once."
  fi
  if command -v certutil >/dev/null 2>&1; then
    if import_nss_databases sh -s -- "$CA_NAME" "$CA_FILE" "${nss_dbs[@]}"; then
      trusted=1
    fi
  elif command -v docker >/dev/null 2>&1; then
    echo "Importing the dev CA with certutil in Docker..."
    docker_args=(--rm -i -v "$CA_FILE:/dev-ca.pem:ro")
    for db in "${nss_dbs[@]}"; do
      docker_args+=(-v "$db:$db")
    done
    # Keep NSS files owned by the profile user, including on rootless Docker.
    if import_nss_databases docker run "${docker_args[@]}" --entrypoint sh nginx:1.27-alpine -c '
      timeout 60 apk add --no-cache nss-tools su-exec >/dev/null || exit 1
      exec su-exec "$(stat -c %u:%g "$3")" sh -s -- "$@"
    ' sh "$CA_NAME" /dev-ca.pem "${nss_dbs[@]}"; then
      trusted=1
    fi
  fi
else
  echo "Could not identify the CA that signed $OUT/localhost.pem. Browser trust was skipped." >&2
fi

if command -v pgrep >/dev/null 2>&1 && {
  pgrep -x chrome >/dev/null 2>&1 ||
    pgrep -x firefox >/dev/null 2>&1 ||
    pgrep -x librewolf >/dev/null 2>&1 ||
    pgrep -x brave >/dev/null 2>&1 ||
    pgrep -x brave-browser >/dev/null 2>&1
}; then
  echo "Note: restart your browser so it reloads the trust store."
fi

if [[ -n "$CA_FILE" ]] && (( ! trusted )); then
  echo "Some certificate databases still need the dev CA. Import it manually:"
  echo "  Chrome:  chrome://certificate-manager -> Local certificates -> Custom -> Import"
  echo "  Firefox / LibreWolf: Settings -> Privacy & Security -> Certificates -> Authorities -> Import"
  echo "  File:    $CA_FILE"
fi

if [[ -n "$CA_FILE" ]]; then
  if command -v trust >/dev/null 2>&1; then
    echo "Optional system-wide trust (needs sudo): sudo trust anchor \"$CA_FILE\""
  elif command -v update-ca-certificates >/dev/null 2>&1; then
    echo "Optional system-wide trust (needs sudo): sudo cp \"$CA_FILE\" /usr/local/share/ca-certificates/transcendence-dev.crt && sudo update-ca-certificates"
  fi
fi

echo
echo "Development TLS is ready."
echo "  Web: https://localhost:8080"
echo "  API: https://localhost:3000"
