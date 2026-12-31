#!/usr/bin/env bash
set -euo pipefail

fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }

[[ $# == 2 || $# == 3 ]] || fail "Usage: bash $0 <previous.apk> <versionName> [versionCode]"
[[ -f $1 ]] || fail "Previous APK not found: $1"
previous=$(realpath -- "$1")
version_name=$2
[[ $version_name =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail 'versionName must be X.Y.Z'
expected_cert=${ANDROID_RELEASE_CERT_SHA256:-}
expected_cert=${expected_cert//:/}
expected_cert=${expected_cert,,}
[[ -z $expected_cert || $expected_cert =~ ^[0-9a-f]{64}$ ]] ||
  fail 'ANDROID_RELEASE_CERT_SHA256 must be a SHA-256 certificate fingerprint'
if [[ $# == 3 ]]; then
  version_code=$3
  [[ $version_code =~ ^[1-9][0-9]{0,9}$ ]] && (( version_code <= 2100000000 )) ||
    fail 'versionCode must be in 1..2100000000 without leading zeroes'
fi

cd -- "$(dirname -- "$0")/.."
manifest_code=$(sed -nE 's/^version:[[:blank:]]+[0-9]+\.[0-9]+\.[0-9]+\+([1-9][0-9]{0,9})[[:blank:]]*$/\1/p' pubspec.yaml)
[[ $manifest_code =~ ^[1-9][0-9]{0,9}$ ]] || fail 'Cannot read release versionCode from pubspec.yaml'

command -v flutter >/dev/null || fail 'Flutter not found; source ../env.sh first'
sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}
[[ -n $sdk ]] || fail 'Android SDK not found; set ANDROID_HOME'
build_tools=
while IFS= read -r dir; do
  if [[ -x $dir/aapt && -x $dir/apksigner ]]; then
    build_tools=$dir
  fi
done < <(printf '%s\n' "$sdk"/build-tools/* | sort -V)
[[ -n $build_tools ]] || fail 'Android Build Tools with aapt and apksigner are required'

badging() { LC_ALL=C "$build_tools/aapt" dump badging "$1"; }
attribute() { sed -nE "s/^package:.*[[:blank:]]$1='([^']+)'.*/\1/p"; }
certificates() {
  LC_ALL=C "$build_tools/apksigner" verify --print-certs "$1" |
    sed -nE \
      -e 's/^Signer #[0-9]+ certificate SHA-256 digest: ([0-9a-f]{64})$/\1/p' \
      -e 's/^V[0-9]+(\.[0-9]+)? Signer( #[0-9]+)?: certificate SHA-256 digest: ([0-9a-f]{64})$/\3/p' |
    sort -u
}

previous_badging=$(badging "$previous") || fail 'Cannot read previous APK'
previous_package=$(sed -nE "s/^package: name='([^']+)'.*/\1/p" <<< "$previous_badging")
previous_code=$(attribute versionCode <<< "$previous_badging")
[[ -n $previous_package && $previous_code =~ ^[1-9][0-9]{0,9}$ ]] || fail 'Invalid package or versionCode in previous APK'
if [[ $# == 2 ]]; then
  version_code=$(( (manifest_code > previous_code ? manifest_code : previous_code) + 1 ))
  (( version_code <= 2100000000 )) || fail 'The next versionCode exceeds the Android limit of 2100000000'
else
  (( version_code > manifest_code )) || fail "versionCode $version_code must exceed pubspec.yaml release $manifest_code"
  (( version_code > previous_code )) || fail "versionCode $version_code must exceed previous APK $previous_code"
fi

destination="build/releases/goodmood-$version_name-$version_code-arm64-v8a.apk"
[[ ! -e $destination ]] || fail "Release artifact already exists: $destination"
previous_certs=$(certificates "$previous") && [[ -n $previous_certs ]] || fail 'Previous APK signature verification failed'

flutter build apk --release --target-platform android-arm64 \
  --build-name="$version_name" --build-number="$version_code"

apk=build/app/outputs/flutter-apk/app-release.apk
metadata=$(badging "$apk") || fail 'Cannot read generated APK'
package=$(sed -nE "s/^package: name='([^']+)'.*/\1/p" <<< "$metadata")
[[ $package == "$previous_package" ]] || fail 'applicationId differs from previous APK'
[[ $(attribute versionCode <<< "$metadata") == "$version_code" ]] || fail 'APK versionCode differs from requested value'
[[ $(attribute versionName <<< "$metadata") == "$version_name" ]] || fail 'APK versionName differs from requested value'
[[ $(grep '^native-code:' <<< "$metadata") == "native-code: 'arm64-v8a'" ]] || fail 'APK must contain only arm64-v8a'
if grep -q '^application-debuggable' <<< "$metadata"; then
  fail 'APK must not be debuggable'
fi
certs=$(certificates "$apk") && [[ -n $certs ]] || fail 'Generated APK signature verification failed'
[[ -z $expected_cert || $certs == "$expected_cert" ]] ||
  fail 'APK signer differs from ANDROID_RELEASE_CERT_SHA256'
signer_changed=false
if [[ $certs != "$previous_certs" ]]; then
  [[ -n $expected_cert ]] || fail 'APK signer differs from previous APK'
  signer_changed=true
  printf '%s\n' 'Signing key changed: this APK requires reinstalling the app.'
fi

mkdir -p -- "$(dirname -- "$destination")"
cp -- "$apk" "$destination"
if [[ -n ${GITHUB_OUTPUT:-} ]]; then
  printf 'signer_changed=%s\n' "$signer_changed" >> "$GITHUB_OUTPUT"
fi
printf 'Verified APK: %s (%s → %s)\n' "$destination" "$previous_code" "$version_code"
