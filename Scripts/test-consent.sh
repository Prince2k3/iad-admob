#!/bin/sh
set -eu
if [ "$#" -lt 1 ] || [ -z "$1" ]; then
    echo 'Usage: Scripts/test-consent.sh SIMULATOR_UDID [xcodebuild options]' >&2
    exit 64
fi
IAD_CONSENT_SIMULATOR=$1
shift
IAD_CONSENT_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
mkdir -p "$IAD_CONSENT_ROOT/.build/results"
xcodegen generate --spec "$IAD_CONSENT_ROOT/Examples/AdMob/project.yml"
exec xcodebuild test \
  -project "$IAD_CONSENT_ROOT/Examples/AdMob/AdMobExamples.xcodeproj" \
  -scheme AdMobConsentVerification \
  -destination "platform=iOS Simulator,id=$IAD_CONSENT_SIMULATOR" \
  -derivedDataPath "$IAD_CONSENT_ROOT/.build/xcode-consent" \
  -resultBundlePath "$IAD_CONSENT_ROOT/.build/results/consent-$(date +%s).xcresult" \
  "$@"
