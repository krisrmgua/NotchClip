#!/bin/sh
# Creates a local self-signed code-signing certificate named "NotchClip Local Signing" in your login keychain.
#
# build-app.sh signs the app with this certificate when it exists. Because the signature stays the same
# across rebuilds, macOS keeps the Keychain access you approved, instead of asking again on every build.
# The certificate never leaves this Mac and is only used for signing.
set -eu

NAME="NotchClip Local Signing"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-identity -p codesigning | grep -q "$NAME"; then
    echo "The certificate \"$NAME\" is already installed."
    exit 0
fi

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

cat > "$WORK/cert.cnf" <<CNF
[req]
distinguished_name = dn
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CNF

openssl req -x509 -newkey rsa:2048 -nodes -keyout "$WORK/private.pem" -out "$WORK/cert.pem" \
    -days 3650 -config "$WORK/cert.cnf" -extensions ext 2>/dev/null

# A random one-time password protects the PKCS#12 bundle while it is imported.
PASS=$(openssl rand -hex 16)
openssl pkcs12 -export -inkey "$WORK/private.pem" -in "$WORK/cert.pem" -out "$WORK/id.p12" \
    -name "$NAME" -passout "pass:$PASS" -legacy 2>/dev/null

security import "$WORK/id.p12" -k "$KEYCHAIN" -P "$PASS" -T /usr/bin/codesign -T /usr/bin/security >/dev/null

echo "Installed \"$NAME\". Rebuild with ./build-app.sh and approve the Keychain prompt once with Always Allow."
