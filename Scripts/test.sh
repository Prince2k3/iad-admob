#!/bin/sh
set -eu
if [ "$#" -lt 1 ] || [ -z "$1" ]; then
    echo 'Usage: Scripts/test-admob.sh SIMULATOR_UDID [xcodebuild options]' >&2
    exit 64
fi
IAD_ADMOB_SIMULATOR=$1
shift
IAD_ADMOB_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
mkdir -p "$IAD_ADMOB_ROOT/.build/results"
xcodegen generate --spec "$IAD_ADMOB_ROOT/Examples/AdMob/project.yml"
exec xcodebuild test \
  -project "$IAD_ADMOB_ROOT/Examples/AdMob/AdMobExamples.xcodeproj" \
  -scheme AdMobVerification \
  -destination "platform=iOS Simulator,id=$IAD_ADMOB_SIMULATOR" \
  -derivedDataPath "$IAD_ADMOB_ROOT/.build/xcode-admob" \
  -resultBundlePath "$IAD_ADMOB_ROOT/.build/results/admob-$(date +%s).xcresult" \
  "$@"
