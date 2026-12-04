# Sourced by bundle.sh (and by a unit test): prints the codesign arguments, one per line.
# SIGN_IDENTITY: a stable code-signing identity (a name or SHA-1 from
#   `security find-identity -v -p codesigning`). Without one the app is signed ad hoc: it still runs
#   with the hardened runtime, but every rebuild is a "new" app to the Keychain.
# $1: the entitlements file.
codesign_args() {
  local entitlements="$1"
  local identity="${SIGN_IDENTITY:-}"
  if [[ -z "$identity" ]]; then
    echo "warning: SIGN_IDENTITY is not set; signing ad hoc (the Keychain can't tell a rebuilt app from a swapped one)" >&2
    identity="-"
  fi
  printf '%s\n' --force --options runtime --entitlements "$entitlements" --timestamp=none --sign "$identity"
}
