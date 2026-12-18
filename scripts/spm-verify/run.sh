#!/bin/bash
# Verifies that the SDK builds and works inside a freshly generated React Native
# app, under Swift Package Manager or CocoaPods.
#
#   scripts/spm-verify/run.sh --rn 0.89.1 --mode spm  [--config Debug|Release]
#   scripts/spm-verify/run.sh --rn 0.89.1 --mode pods [--config Release] [--use-frameworks static|dynamic]
#   --repo <path>   package a different checkout (default: this repository)
#   --keep          keep the scratch directory after a PASS (always kept on FAIL)
#
# Builds in a scratch directory outside the repository from a real `npm pack`
# tarball (so it checks what ships), needs a booted iOS simulator, and prints one
# final line:  RESULT rn=<v> mode=<m> config=<c> frameworks=<f|none> PASS|FAIL <reason>
# Exit status: 0 on PASS, 1 on FAIL.

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$SCRIPT_DIR/../.." && pwd)"
RN=""; MODE=""; CONFIG="Debug"; FRAMEWORKS=""; KEEP=0
APP_NAME="VerifyApp"
OBSERVE_SECONDS=20
FIVE_FRAMEWORKS=(CashfreePG CashfreePGUISDK CashfreePGCoreSDK CashfreeAnalyticsSDK CFNetworkSDK)

while [ $# -gt 0 ]; do
  case "$1" in
    --rn) RN="$2"; shift 2 ;;
    --mode) MODE="$2"; shift 2 ;;
    --config) CONFIG="$2"; shift 2 ;;
    --use-frameworks) FRAMEWORKS="$2"; shift 2 ;;
    --repo) REPO="$(cd "$2" 2>/dev/null && pwd)" || { echo "--repo: no such directory: $2" >&2; exit 2; }; shift 2 ;;
    --keep) KEEP=1; shift ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

label_frameworks="${FRAMEWORKS:-none}"
result() { echo "RESULT rn=${RN} mode=${MODE} config=${CONFIG} frameworks=${label_frameworks} $*"; }

[ -f "$REPO/package.json" ] || { echo "no package.json in $REPO" >&2; exit 2; }

if [ -z "$RN" ] || { [ "$MODE" != spm ] && [ "$MODE" != pods ]; } ||
   { [ "$CONFIG" != Debug ] && [ "$CONFIG" != Release ]; } ||
   { [ -n "$FRAMEWORKS" ] && [ "$FRAMEWORKS" != static ] && [ "$FRAMEWORKS" != dynamic ]; }; then
  echo "usage: run.sh --rn <version> --mode spm|pods [--config Debug|Release] [--use-frameworks static|dynamic] [--repo <path>] [--keep]" >&2
  exit 2
fi

# Node must trust the corporate proxy's CA; never disable TLS verification.
export NODE_USE_SYSTEM_CA=1
WORK="$(mktemp -d "${TMPDIR:-/tmp}/spm-verify.XXXXXX")"
LOGS="$WORK/logs"; mkdir -p "$LOGS"
APP="$WORK/$APP_NAME"
METRO_PID=""

cleanup() {
  if [ -n "$METRO_PID" ]; then pkill -P "$METRO_PID" 2>/dev/null; kill "$METRO_PID" 2>/dev/null; fi
}
trap cleanup EXIT

say() { echo "==> $*" >&2; }

fail() {
  result "FAIL $*"
  echo "scratch directory kept: $WORK" >&2
  KEEP=1
  exit 1
}

# step <name> <command...>: runs with output in $LOGS/<name>.log; on failure
# reports the step name, its exit code and the most telling log line.
step() {
  local name="$1"; shift
  say "$name"
  "$@" > "$LOGS/$name.log" 2>&1
  local rc=$?
  if [ $rc -ne 0 ]; then
    local hint
    hint="$(grep -aiE 'error|fail|cannot|mixed|exit' "$LOGS/$name.log" | tail -1 | cut -c1-240)"
    fail "$name failed (exit $rc): ${hint:-see $LOGS/$name.log}"
  fi
}

booted_udid() {
  xcrun simctl list devices booted -j | /usr/bin/python3 -I -c '
import json, sys
for runtime in json.load(sys.stdin)["devices"].values():
    for d in runtime:
        if d["state"] == "Booted":
            print(d["udid"]); sys.exit(0)
'
}

# A clean environment: the default `pod` on this machine is broken by user-level
# Ruby/Homebrew state.
clean_pod_install() {
  ( cd "$APP/ios" && env -i HOME="$HOME" PATH="/usr/bin:/bin:/opt/homebrew/bin:$(dirname "$(command -v node)")" \
      LANG=en_US.UTF-8 NODE_USE_SYSTEM_CA=1 ${FRAMEWORKS:+USE_FRAMEWORKS=$FRAMEWORKS} pod install )
}

UDID="$(booted_udid)"
[ -n "$UDID" ] || fail "no booted iOS simulator"

crash_count() { ls "$HOME/Library/Logs/DiagnosticReports/${APP_NAME}-"*.ips 2>/dev/null | wc -l | tr -d ' '; }
CRASHES_BEFORE="$(crash_count)"

# 1. Package what would be published.
say "npm-pack"
( cd "$REPO" && npm pack --ignore-scripts --pack-destination "$WORK" ) > "$LOGS/npm-pack.log" 2>&1 \
  || fail "npm-pack failed: $(tail -1 "$LOGS/npm-pack.log")"
TARBALL="$(ls "$WORK"/react-native-cashfree-pg-sdk-*.tgz 2>/dev/null | head -1)"
[ -n "$TARBALL" ] || fail "npm-pack produced no tarball"

# 2. Generate the app. SPM mode takes the RN default; pods mode opts out of SPM and
#    installs pods itself (clean env) rather than inside `init`.
cd "$WORK" || fail "cannot enter scratch directory"
if [ "$MODE" = spm ]; then
  step init npx --yes @react-native-community/cli@latest init "$APP_NAME" --version "$RN" --skip-git-init
else
  step init npx --yes @react-native-community/cli@latest init "$APP_NAME" --version "$RN" --skip-git-init --skip-spm --install-pods false
fi
cd "$APP" || fail "init produced no $APP_NAME directory"

# 3. Add the SDK from the tarball (lifecycle scripts off: `prepare` needs bob).
step npm-install npm install "$TARBALL" --ignore-scripts
# Tag the markers with a token unique to this run: every run installs the same bundle
# id printing the same markers, so an untagged grep could pass on an earlier run's lines.
RUN_ID="run$(date +%s)p$$r$RANDOM"
sed "s/__SPM_VERIFY_RUN__/$RUN_ID/" "$SCRIPT_DIR/App.tsx" > "$APP/App.tsx" || fail "cannot copy App.tsx"
grep -q "const RUN = '$RUN_ID';" "$APP/App.tsx" || fail "App.tsx run token was not substituted"

# 4. Native dependency resolution.
if [ "$MODE" = spm ]; then
  step spm-setup npx react-native spm add --deintegrate --yes
else
  step pod-install clean_pod_install
fi

# 5. Build.
if [ -d "$APP/ios/$APP_NAME.xcworkspace" ]; then
  BUILD_TARGET=(-workspace "$APP/ios/$APP_NAME.xcworkspace")
else
  BUILD_TARGET=(-project "$APP/ios/$APP_NAME.xcodeproj")
fi
step build xcodebuild "${BUILD_TARGET[@]}" -scheme "$APP_NAME" -configuration "$CONFIG" -sdk iphonesimulator \
  -destination "id=$UDID" -derivedDataPath "$WORK/dd" CODE_SIGNING_ALLOWED=NO build
APP_BUNDLE="$WORK/dd/Build/Products/$CONFIG-iphonesimulator/$APP_NAME.app"
[ -d "$APP_BUNDLE" ] || fail "build succeeded but $APP_BUNDLE is missing"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP_BUNDLE/Info.plist")"

# 6. SPM mode must embed all five native frameworks.
if [ "$MODE" = spm ]; then
  for fw in "${FIVE_FRAMEWORKS[@]}"; do
    [ -d "$APP_BUNDLE/Frameworks/$fw.framework" ] || fail "framework $fw.framework not embedded in the app"
  done
fi

# 7. Debug apps fetch their JavaScript from Metro; Release apps embed it.
if [ "$CONFIG" = Debug ]; then
  lsof -nP -iTCP:8081 -sTCP:LISTEN > /dev/null 2>&1 && fail "port 8081 is busy; stop the running Metro first"
  say "metro"
  ( cd "$APP" && exec npx react-native start --port 8081 ) > "$LOGS/metro.log" 2>&1 &
  METRO_PID=$!
  for _ in $(seq 1 60); do
    curl -s localhost:8081/status 2>/dev/null | grep -q running && break
    sleep 1
  done
  curl -s localhost:8081/status 2>/dev/null | grep -q running || fail "Metro did not start"
  curl -s "localhost:8081/index.bundle?platform=ios&dev=true" > /dev/null || fail "Metro could not bundle the app"
fi

# 8. Install, launch (never under --console: that ties the app to the launcher) and observe.
xcrun simctl uninstall "$UDID" "$BUNDLE_ID" > /dev/null 2>&1
step install xcrun simctl install "$UDID" "$APP_BUNDLE"
say "launch"
LAUNCHED_AT="$(date '+%Y-%m-%d %H:%M:%S')"
xcrun simctl launch "$UDID" "$BUNDLE_ID" > "$LOGS/launch.log" 2>&1 || fail "launch failed: $(tail -1 "$LOGS/launch.log")"
sleep "$OBSERVE_SECONDS"
# Read the log afterwards rather than streaming it: a stream attaches a moment after
# launch and would miss the first markers. Run inside the simulator (no admin needed).
xcrun simctl spawn "$UDID" log show --info --debug --style compact --start "$LAUNCHED_AT" \
  --predicate "eventMessage CONTAINS \"SPM_VERIFY $RUN_ID\"" > "$LOGS/device.log" 2>&1

# 9. Verdict.
running=$(xcrun simctl spawn "$UDID" launchctl list 2>/dev/null | awk -v id="UIKitApplication:$BUNDLE_ID" 'index($3, id) == 1 && $1 != "-" {print $1}' | head -1)
[ -n "$running" ] || fail "app is not running after ${OBSERVE_SECONDS}s"
CRASHES_AFTER="$(crash_count)"
[ "$CRASHES_AFTER" = "$CRASHES_BEFORE" ] || fail "new crash report(s) for $APP_NAME in ~/Library/Logs/DiagnosticReports"
grep -aq 'SPM_VERIFY '"$RUN_ID"' setCallback done' "$LOGS/device.log" || fail "marker missing: setCallback done"
grep -aq 'SPM_VERIFY '"$RUN_ID"' upiApps=' "$LOGS/device.log" || fail "marker missing: upiApps"
grep -aq 'SPM_VERIFY '"$RUN_ID"' onError bogus_order ' "$LOGS/device.log" || fail "marker missing: onError for bogus_order (native -> JS did not round-trip)"

[ "$KEEP" = 1 ] || rm -rf "$WORK"
result "PASS"
exit 0
