#!/bin/sh
# Komutu sistem kök sertifikaları + isteğe bağlı ek sertifikalarla (proxy / antivirüs HTTPS taraması) çalıştırır.
#   Derlemede: ek sertifikalar /tmp/certs'e bind-mount edilir, birleşik paket tmpfs'te (/tmp/ca) tutulur:
#   hiçbiri imaj katmanına yazılmaz.
#   Kullanım: sh ca-run.sh <komut> [argümanlar...]
set -e
CERT_DIR="${EXTRA_CA_DIR:-/tmp/certs}"
BUNDLE_DIR="${CA_BUNDLE_DIR:-/tmp/ca}"
mkdir -p "$BUNDLE_DIR"
B="$BUNDLE_DIR/bundle.pem"
cat /etc/ssl/certs/ca-certificates.crt > "$B"
for f in "$CERT_DIR"/*.crt; do
  [ -f "$f" ] && { cat "$f" >> "$B"; echo "[ca-run] ek sertifika: $(basename "$f")"; }
done
export PIP_CERT="$B" REQUESTS_CA_BUNDLE="$B" SSL_CERT_FILE="$B" GIT_SSL_CAINFO="$B"
exec "$@"
