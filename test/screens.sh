#!/bin/bash
# Opens each screen on a simulated iPhone and takes a picture. screens.sh <device id> <app> <output folder>
ID=$1; APP=$2; O=$3; A=uk.co.jzmxl.roamed; mkdir -p "$O"; xcrun simctl install "$ID" "$APP"
xcrun simctl privacy "$ID" grant photos $A; xcrun simctl privacy "$ID" grant location $A
xcrun simctl status_bar "$ID" override --time 9:41 --batteryState charged --batteryLevel 100 || true
show() { xcrun simctl launch --terminate-running-process "$ID" $A "$@" > /dev/null; }
shot() { xcrun simctl io "$ID" screenshot "$O/$1.png" 2> /dev/null; }
show -screen map -look gold; sleep 25; shot 00first
for l in gold passport night; do
  for s in map flat uk card settings places country trips trip passport badges scratch scratched; do show -screen $s -look $l -demo yes; sleep 9; shot $l-$s; done
  show -screen replay -look $l -demo yes -at 4.4; sleep 14; shot $l-replay1; show -screen replay -look $l -demo yes -at 30; sleep 10; shot $l-replay2
done
show -screen europe -look gold -demo yes; sleep 9; shot gold-europe; show -screen scratchregion -look gold -demo yes; sleep 12; shot gold-region
show -screen scratch -place MDV -look gold -demo yes; sleep 14; shot gold-islands; show -screen photos -look gold -demo yes; sleep 9; shot gold-photos
show -screen pin -look passport -demo yes; sleep 9; shot passport-pin; show -screen newtrip -look night -demo yes; sleep 9; shot night-tripedit; show -screen places -show 3 -look gold -demo yes; sleep 8; shot gold-pins
xcrun simctl ui "$ID" content_size accessibility-large; for s in map trip passport settings; do show -screen $s -look night -demo yes; sleep 9; shot big-$s; done; xcrun simctl ui "$ID" content_size large
# A tap on the globe has to open the country that's under it.
show -screen tap -look gold -demo yes; sleep 10; shot gold-tap
# Your map must still be there after leaving and closing the app, and the widget must get its picture.
show -screen map -look gold -demo yes -keep yes; sleep 8; xcrun simctl launch "$ID" com.apple.Preferences > /dev/null; sleep 6; xcrun simctl terminate "$ID" $A; show -screen map -look gold; sleep 9; shot 01kept
D=$(xcrun simctl get_app_container "$ID" $A data); cp /tmp/roamed-glance/glance.json "$O/" || true
show -screen video -look gold -demo yes; for i in $(seq 60); do sleep 5; [ -f "$D/Documents/replay.mp4" ] && break; done; sleep 2; cp "$D/Documents/replay.mp4" "$O/" || true
ls -la "$D/Documents" /tmp/roamed-glance > "$O/files.txt" 2>&1; for f in $(ls ~/Library/Logs/DiagnosticReports 2> /dev/null | grep -i roamed | head -3); do cp ~/Library/Logs/DiagnosticReports/$f "$O/crash-$f.txt"; done
cd "$O" && for f in *.png; do sips -Z 1100 "$f" > /dev/null; done; ls
