#!/bin/zsh
# Builds and runs the apps in a simulator from the command line. Usage:
#   sim.sh build <ios|tvos>            build the simulator app, print errors
#   sim.sh run <ios|tvos> <shot> [wait] [launch args...]   install, launch with args, wait, screenshot to /tmp/shots/<shot>.png
#   sim.sh shot <ios|tvos> <shot>      screenshot only
set -e
cd "$(dirname "$0")"
BUNDLE=com.happycollision.darbydo
plat=$2
if [[ $plat == tvos ]]; then
  SCHEME=DarbyDo-tvOS; SDK=appletvsimulator; DD=build/tvos; PROD=Debug-appletvsimulator
  DEV=$(xcrun simctl list devices available | grep -E "Apple TV 4K \(3rd generation\) \(at 1080p\)" | tail -n 1 | grep -oE "[0-9A-F-]{36}")
else
  SCHEME=DarbyDo-iOS; SDK=iphonesimulator; DD=build/ios; PROD=Debug-iphonesimulator
  NAME=${IOS_DEVICE:-iPad (A16)}
  DEV=$(xcrun simctl list devices available | grep -F "$NAME (" | tail -n 1 | grep -oE "[0-9A-F-]{36}")
fi
mkdir -p /tmp/shots
# A simulated iPad stays in portrait and shows the landscape app sideways; turn the picture upright.
capture() {
  local file=/tmp/shots/$1.png
  xcrun simctl io $DEV screenshot $file >/dev/null 2>&1
  if (( $(sips -g pixelWidth $file | awk '/pixelWidth/ {print $2}') < $(sips -g pixelHeight $file | awk '/pixelHeight/ {print $2}') )); then
    sips -r 270 $file >/dev/null
  fi
  echo $file
}
case $1 in
  build)
    xcodegen -q
    xcodebuild -project DarbyDo.xcodeproj -scheme $SCHEME -configuration Debug -sdk $SDK -derivedDataPath $DD CODE_SIGNING_ALLOWED=NO build 2>&1 | grep -E "error:|BUILD (SUCCEEDED|FAILED)" | sort -u | head -n ${MAXERR:-40}
    ;;
  run)
    shot=$3; wait=${4:-3}; shift 4 2>/dev/null || shift $#
    xcrun simctl boot $DEV 2>/dev/null || true
    xcrun simctl bootstatus $DEV >/dev/null 2>&1 || true
    xcrun simctl terminate $DEV $BUNDLE 2>/dev/null || true
    xcrun simctl install $DEV "$DD/Build/Products/$PROD/Darby Do.app"
    xcrun simctl launch $DEV $BUNDLE "$@" >/dev/null
    sleep $wait
    capture $shot
    ;;
  shot)
    capture $3
    ;;
esac
