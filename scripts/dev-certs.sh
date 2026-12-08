#!/usr/bin/env bash
# Generate local TLS certificates for development.
#
# Uses mkcert when it is installed and can trust its CA. Otherwise it creates a
# small local CA with openssl and imports it into the NSS databases used by
# Chrome/Chromium and Firefox. When the host has no certutil, the import runs in
# the project's nginx image, so neither sudo nor extra host packages are needed.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$ROOT/certs"
CA_NAME="Transcendence Local Dev CA"
FORCE="${1:-}"
used_mkcert=0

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
    used_mkcert=1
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

# mkcert installs its own trusted CA; the openssl CA needs an explicit import.
CA_FILE=""
if (( ! used_mkcert )) && [[ -f "$OUT/local-ca.pem" ]]; then
  CA_FILE="$OUT/local-ca.pem"
fi

trusted=0
if [[ -n "$CA_FILE" ]]; then
  import_nss_host() {
    local db="$1"

    mkdir -p "$db"
    if [[ ! -f "$db/cert9.db" ]]; then
      certutil -d "sql:$db" -N --empty-password </dev/null >/dev/null 2>&1 || true
    fi

    # Replace an older copy of the dev CA, if present.
    certutil -d "sql:$db" -D -n "$CA_NAME" </dev/null >/dev/null 2>&1 || true
    if certutil -d "sql:$db" -A -t "C,," -n "$CA_NAME" -i "$CA_FILE" </dev/null >/dev/null 2>&1; then
      echo "Trusted the dev CA in $db"
      trusted=1
    fi
  }

  if command -v certutil >/dev/null 2>&1; then
    import_nss_host "$HOME/.pki/nssdb"

    for profile in "$HOME"/.mozilla/firefox/*/; do
      if [[ -f "$profile/cert9.db" ]]; then
        import_nss_host "${profile%/}"
      fi
    done
  elif command -v docker >/dev/null 2>&1; then
    echo "Importing the dev CA with certutil in Docker..."
    NSSDB="$HOME/.pki/nssdb"
    mkdir -p "$NSSDB"

    docker_args=(--rm -e "CA_NAME=$CA_NAME" -v "$OUT:/certs:ro" -v "$NSSDB:/nssdb")
    if [[ -d "$HOME/.mozilla/firefox" ]]; then
      docker_args+=(-v "$HOME/.mozilla/firefox:/firefox")
    fi

    if docker run "${docker_args[@]}" nginx:1.27-alpine sh -c '
      timeout 60 apk add --no-cache nss-tools >/dev/null 2>&1 || exit 1

      import_db() {
        db="$1"
        if [ ! -f "$db/cert9.db" ]; then
          certutil -d "sql:$db" -N --empty-password </dev/null >/dev/null 2>&1 || true
        fi
        certutil -d "sql:$db" -D -n "$CA_NAME" </dev/null >/dev/null 2>&1 || true
        certutil -d "sql:$db" -A -t "C,," -n "$CA_NAME" -i /certs/local-ca.pem </dev/null || return 1
        echo "Trusted the dev CA in $db"
      }

      import_db /nssdb || exit 1
      for db in /firefox/*/; do
        if [ -f "$db/cert9.db" ]; then
          import_db "$db" || true
        fi
      done
    '; then
      trusted=1

      # Rootful Docker writes as root; hand the NSS files back to the user.
      if ! docker info --format '{{json .SecurityOptions}}' 2>/dev/null | grep -q rootless; then
        docker run --rm --entrypoint chown -v "$NSSDB:/nssdb" nginx:1.27-alpine \
          -R "$(id -u):$(id -g)" /nssdb >/dev/null 2>&1 || true
      fi
    fi
  fi
fi

if command -v pgrep >/dev/null 2>&1 && {
  pgrep -x chrome >/dev/null 2>&1 ||
    pgrep -x firefox >/dev/null 2>&1 ||
    pgrep -x brave >/dev/null 2>&1 ||
    pgrep -x brave-browser >/dev/null 2>&1
}; then
  echo "Note: restart your browser so it reloads the trust store."
fi

if [[ -n "$CA_FILE" ]] && (( ! trusted )); then
  echo "Could not import the dev CA automatically. Import it manually:"
  echo "  Chrome:  chrome://certificate-manager -> Local certificates -> Custom -> Import"
  echo "  Firefox: Settings -> Privacy & Security -> Certificates -> Authorities -> Import"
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
