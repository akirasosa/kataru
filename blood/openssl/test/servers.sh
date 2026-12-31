#!/bin/sh
# Usage: servers.sh <folder>
# Makes two authorities, of which root.pem is the one the tests trust, and starts a server for each kind of certificate.
# Prints "<kind> <port> <process>" for each. All answer a GET with a page but `echo`, which gives each line back reversed.
# They end by themselves.
set -eu
cd "$1"

authority() {
  openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -keyout "$1.key" -out "$1.pem" -subj "/CN=$1" \
    -days 30 -addext keyUsage=critical,keyCertSign 2>/dev/null
}

# <kind> <authority> <host> <usage> <first day> <last day>
certificate() {
  openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -keyout "$1.key" -out "$1.csr" -subj "/CN=$1" 2>/dev/null
  printf 'basicConstraints=critical,CA:FALSE\nsubjectAltName=DNS:%s\nextendedKeyUsage=%s\n' "$3" "$4" >"$1.ext"
  openssl ca -batch -notext -config ca.cnf -cert "$2.pem" -keyfile "$2.key" -in "$1.csr" -extfile "$1.ext" \
    -startdate "$5" -enddate "$6" -out "$1.pem" 2>/dev/null
}

# <kind> <certificate> <flag>...
serve() {
  kind=$1 cert=$2
  shift 2
  timeout 30 openssl s_server -accept 127.0.0.1:0 -cert "$cert.pem" -key "$cert.key" "$@" >"$kind.log" 2>&1 </dev/null &
  while ! grep -q '^ACCEPT' "$kind.log" 2>/dev/null; do
    kill -0 $!
    sleep 0.02
  done
  echo "$kind $(sed -n 's/^ACCEPT.*://p' "$kind.log") $(pgrep -P $!)"
}

mkdir issued
: >issued/index
echo 01 >issued/serial
cat >ca.cnf <<'CNF'
[ca]
default_ca = here
[here]
database = issued/index
serial = issued/serial
new_certs_dir = issued
default_md = sha256
policy = any
unique_subject = no
[any]
commonName = supplied
CNF

authority root
authority stranger
long_ago=20200101000000Z
far_off=20450101000000Z
certificate good root good.test serverAuth $long_ago $far_off
certificate expired root good.test serverAuth $long_ago 20200201000000Z
certificate early root good.test serverAuth 20440101000000Z $far_off
certificate client root good.test clientAuth $long_ago $far_off
certificate unknown stranger good.test serverAuth $long_ago $far_off

serve good good -www
serve tls12 good -www -tls1_2
serve tls11 good -www -tls1_1 -cipher ALL:@SECLEVEL=0
serve expired expired -www
serve early early -www
serve client client -www
serve unknown unknown -www
serve echo good -rev
