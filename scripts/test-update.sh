#!/bin/zsh
# End-to-end test of in-app updates: an older Cone Player updates itself from the live feed.
#
#   scripts/test-update.sh [--from VERSION]
#
# Puts the app from VERSION's GitHub Release (default 0.3.4) in build/e2e, runs it, chooses
# Check for Updates…, installs the update through Sparkle's windows, and checks that the copy
# relaunched as the feed's latest version with a verified signature.
#
# Safe to run beside the copy in /Applications: everything is aimed at the test copy's
# process ID, never at the app by name, and nothing is typed (the menu and buttons are
# pressed through Accessibility). Needs Accessibility access for the terminal running it,
# and `gh` signed in (to download the release).
set -euo pipefail

FROM=0.3.4
while [[ $# -gt 0 ]]; do
    case $1 in
        --from) FROM=$2; shift 2 ;;
        *) echo "Usage: $0 [--from VERSION]" >&2; exit 2 ;;
    esac
done

ROOT=${0:A:h:h}
E2E=$ROOT/build/e2e
APP="$E2E/Cone Player.app"
BINARY="$APP/Contents/MacOS/ConePlayer"
FEED=https://jeffevertse.github.io/cone-player-releases/appcast.xml
REPO=jeffevertse/cone-player
WORK=$(mktemp -d)
LOG=$WORK/sparkle.log
PID=""
LOGGER=""

say() { print -r -- "==> $*"; }
fail() { print -r -- "FAIL: $*" >&2; exit 1; }

cleanup() {
    [[ -n $LOGGER ]] && kill $LOGGER 2>/dev/null || true
    # Close whichever test copy is still running: the original or the relaunched one.
    for pid in $(pgrep -f "^$BINARY" || true); do quit_app $pid || kill $pid 2>/dev/null || true; done
    hdiutil detach -quiet "$WORK/mount" 2>/dev/null || true
    rm -rf "$WORK"
}
trap cleanup EXIT

version_of() { /usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$1/Contents/Info.plist"; }

# Runs AppleScript against the test copy's process only.
on_process() {
    osascript -e "tell application \"System Events\" to tell (first process whose unix id is $1)" -e "$2" -e "end tell"
}

quit_app() {
    on_process $1 'click (first menu item of menu 1 of menu bar item 2 of menu bar 1 whose name starts with "Quit")' >/dev/null 2>&1
    for _ in {1..20}; do kill -0 $1 2>/dev/null || return 0; sleep 0.5; done
    return 1
}

# What the test copy's windows show, for a failure message.
describe_windows() {
    on_process $1 'set out to ""
repeat with w in windows
    set out to out & "[" & (name of w as text) & "] "
    repeat with b in buttons of w
        set out to out & "<" & (name of b as text) & "> "
    end repeat
end repeat
out' 2>&1 || true
}

# Waits up to $2 seconds for a window of process $1 to show a button named $3, then clicks it.
click_button() {
    local pid=$1 timeout=$2 name=$3
    for _ in $(seq 1 $timeout); do
        if [[ $(on_process $pid "repeat with w in windows
    if exists button \"$name\" of w then
        click button \"$name\" of w
        return \"clicked\"
    end if
end repeat
return \"\"" 2>/dev/null) == clicked ]]; then
            return 0
        fi
        sleep 1
    done
    print -r -- "Windows: $(describe_windows $pid)" >&2
    return 1
}

LATEST=$(curl -fsSL "$FEED" | sed -n 's/.*<sparkle:shortVersionString>\(.*\)<\/sparkle:shortVersionString>.*/\1/p' | sort -V | tail -1)
[[ -n $LATEST ]] || fail "couldn't read the latest version from $FEED"
say "The feed offers $LATEST; testing an update from $FEED"
[[ $(printf '%s\n%s\n' $FROM $LATEST | sort -V | tail -1) == $LATEST && $FROM != $LATEST ]] ||
    fail "--from $FROM isn't older than the feed's $LATEST"

pgrep -f "^$BINARY" >/dev/null && fail "a test copy is already running from build/e2e"

say "Putting $FROM in build/e2e"
gh release download "v$FROM" -R $REPO -p "ConePlayer-$FROM.dmg" -D "$WORK" >/dev/null
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$WORK/mount" "$WORK/ConePlayer-$FROM.dmg"
rm -rf "$APP"
mkdir -p "$E2E"
ditto "$WORK/mount/Cone Player.app" "$APP"
hdiutil detach -quiet "$WORK/mount"
[[ $(version_of "$APP") == $FROM ]] || fail "the DMG holds $(version_of "$APP"), not $FROM"

/usr/bin/log stream --style compact --predicate 'process == "ConePlayer" OR process CONTAINS "Sparkle" OR process == "Autoupdate"' >"$LOG" 2>&1 &
LOGGER=$!

say "Starting it"
"$BINARY" >/dev/null 2>&1 &
PID=$!
for _ in {1..30}; do
    on_process $PID 'count windows' >/dev/null 2>&1 && break
    sleep 1
done
sleep 2

say "Check for Updates…"
on_process $PID 'click menu item "Check for Updates…" of menu 1 of menu bar item 2 of menu bar 1' >/dev/null ||
    fail "no Check for Updates… in the app menu"
click_button $PID 60 "Install Update" || fail "Sparkle didn't offer the update"
say "Downloading"
click_button $PID 300 "Install and Relaunch" || fail "the update didn't download and verify"
say "Installing and relaunching"

for _ in {1..60}; do kill -0 $PID 2>/dev/null || break; sleep 1; done
kill -0 $PID 2>/dev/null && { print -r -- "Windows: $(describe_windows $PID)" >&2; fail "$FROM didn't quit to install the update"; }
NEW=""
for _ in {1..60}; do
    NEW=$(pgrep -f "^$BINARY" | head -1 || true)
    [[ -n $NEW ]] && break
    sleep 1
done
[[ -n $NEW ]] || fail "the updated copy didn't relaunch"

INSTALLED=$(version_of "$APP")
[[ $INSTALLED == $LATEST ]] || fail "build/e2e holds $INSTALLED after the update, not $LATEST"
codesign --verify --deep --strict "$APP" || fail "the updated app's signature doesn't verify"
grep -q "EdDSA signature is correct" "$LOG" || say "(Sparkle's 'EdDSA signature is correct' line wasn't in the log; the update still installed)"

say "PASS: $FROM updated itself to $INSTALLED and relaunched"
