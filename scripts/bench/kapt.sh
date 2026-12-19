#!/bin/zsh
# Acceptance benchmark: Kapt's default MP4 export vs Kap 3.6 (ffmpeg libx264 defaults).
# Bar (spec §5.2): Kapt KB <= Kap KB  AND  Kapt VMAF >= Kap VMAF - 1.5.
# Usage: scripts/bench/kapt.sh <clip.mov> [more clips...]   (requires ffmpeg with libvmaf)
# Clips must be 8-bit 4:2:0 tagged BT.709 (Kapt recordings, or *_rec.mov from make-clips.sh).
set -uo pipefail
root=${0:A:h:h:h}
[[ $# -gt 0 ]] || { echo "usage: $0 <clip.mov>..." >&2; exit 2; }
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
(cd $root/Packages/KaptCore && swift build -c release --product kapt-cli >/dev/null) || exit 1
cli=$root/Packages/KaptCore/.build/release/kapt-cli
out=$(mktemp -d)

vmaf() { ffmpeg -hide_banner -i $1 -i $2 -lavfi "[0]format=yuv420p[d];[1]format=yuv420p[r];[d][r]libvmaf=n_threads=8" -f null - 2>&1 \
  | grep -o 'VMAF score: [0-9.]*' | awk '{print $3}'; }
kb() { echo $(( $(stat -f%z $1) / 1024 )); }

failed=0
printf "%-28s %10s %8s %10s %8s  %s\n" clip "Kap KB" VMAF "Kapt KB" VMAF verdict
for clip in "$@"; do
  name=${clip:t:r}
  ffmpeg -hide_banner -loglevel error -y -i $clip -c:v libx264 -pix_fmt yuv420p -an $out/$name-kap.mp4 || { failed=1; continue; }
  $cli export $clip $out/$name-kapt.mp4 --format mp4H264 --mute >/dev/null || { failed=1; continue; }
  kap_kb=$(kb $out/$name-kap.mp4); kapt_kb=$(kb $out/$name-kapt.mp4)
  kap_v=$(vmaf $out/$name-kap.mp4 $clip); kapt_v=$(vmaf $out/$name-kapt.mp4 $clip)
  verdict=$(awk -v a=$kapt_kb -v b=$kap_kb -v va=$kapt_v -v vb=$kap_v 'BEGIN { print (a <= b && va >= vb - 1.5) ? "PASS" : "FAIL" }')
  [[ $verdict == PASS ]] || failed=1
  printf "%-28s %10d %8.2f %10d %8.2f  %s\n" $name $kap_kb $kap_v $kapt_kb $kapt_v $verdict
done
rm -rf $out
exit $failed
