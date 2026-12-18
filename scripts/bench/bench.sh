#!/bin/zsh
# Encodes a master clip with each candidate encoder and prints size + VMAF + PSNR.
# Usage: bench.sh <master.mov>   (run from the workdir; requires ffmpeg with libvmaf, avconvert)
src=$1; base=${src:r}; mkdir -p out
report() {
  local name=$1 o=$2 secs=$3
  local vmaf=$(ffmpeg -hide_banner -i $o -i $src -lavfi "[0]format=yuv420p[d];[1]format=yuv420p[r];[d][r]libvmaf=n_threads=8" -f null - 2>&1 | grep -o 'VMAF score: [0-9.]*' | awk '{print $3}')
  local psnr=$(ffmpeg -hide_banner -i $o -i $src -lavfi "[0]format=yuv420p[d];[1]format=yuv420p[r];[d][r]psnr" -f null - 2>&1 | grep -o 'average:[0-9.inf]*' | cut -d: -f2)
  printf "%-8s %-30s %8.0f KB  vmaf=%-7.2f psnr=%-6.2f %5.1fs\n" $base $name $(( $(stat -f%z $o)/1024.0 )) $vmaf $psnr $secs
}
enc() {
  local name=$1; shift; local o=out/${base}_$name.mp4
  local t0=$(date +%s.%N); ffmpeg -hide_banner -loglevel error -y -i $src "$@" -an $o; local t1=$(date +%s.%N)
  report $name $o $((t1-t0))
}
enc kap_x264_crf23 -c:v libx264 -pix_fmt yuv420p            # what Kap 3.6 does (ffmpeg defaults)
enc x265_crf28     -c:v libx265 -pix_fmt yuv420p -tag:v hvc1 -x265-params log-level=error
for c in h264 hevc; do
  for q in 55 65; do enc vt_${c}_q${q}_g12 -c:v ${c}_videotoolbox -q:v $q -pix_fmt yuv420p; done   # ffmpeg default GOP (12)
  for q in 55 60 65 70; do enc vt_${c}_q${q}_g300 -c:v ${c}_videotoolbox -q:v $q -g 300 -pix_fmt yuv420p; done
done
for p in PresetHighestQuality PresetHEVCHighestQuality; do   # AVAssetExportSession presets
  o=out/${base}_av_$p.mp4; rm -f $o; t0=$(date +%s.%N); avconvert -s $src -o $o -p $p >/dev/null 2>&1; t1=$(date +%s.%N)
  report av_$p $o $((t1-t0))
done
