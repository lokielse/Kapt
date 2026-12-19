#!/bin/zsh
# Generates two synthetic screen-recording masters (ProRes 4444, 1440x900@30, 12s):
#   scroll.mov - code editor scrolling at 0-1500 px/s with pauses (hard case)
#   static.mov - static editor with a moving cursor and a blinking caret (typical case)
# Usage: make-clips.sh <workdir>   (requires: ffmpeg, gh, swift)
set -e
dir=${1:?workdir}; here=${0:A:h}; mkdir -p $dir; cd $dir
for f in h264.ts process.ts utils.ts; do gh api repos/wulkano/Kap/contents/main/converters/$f --jq .content | base64 -d; done > code.txt
cat code.txt code.txt > code2.txt
swift $here/render.swift code2.txt tall.png 1440
ffmpeg -hide_banner -loglevel error -y -loop 1 -framerate 30 -i tall.png -t 12 \
  -vf "crop=1440:900:0:'if(lt(t,2),0,if(lt(t,5),(t-2)*400,if(lt(t,7),1200,1200+(t-7)*1500)))',format=yuv444p10le" \
  -c:v prores_ks -profile:v 4 scroll.mov
ffmpeg -hide_banner -loglevel error -y -loop 1 -framerate 30 -i tall.png -f lavfi -i "color=white:s=12x18:r=30" -f lavfi -i "color=0x4aa3ff:s=2x16:r=30" -t 12 \
  -filter_complex "[0]crop=1440:900:0:3000[bg];[bg][1]overlay=x='300+600*abs(sin(t/3))':y='200+400*abs(cos(t/4))':shortest=1[a];[a][2]overlay=x='600+mod(floor(t*8),40)*8':y=450:enable='lt(mod(t,1),0.5)',format=yuv444p10le" \
  -c:v prores_ks -profile:v 4 static.mov
# Recording-like sources for kapt.sh: 8-bit 4:2:0 HEVC tagged BT.709, i.e. what Kapt itself records.
# Comparing from the 10-bit 4:4:4 masters (or untagged/sRGB-tagged sources) penalizes Kapt for
# AVFoundation's (correct) conversions that ffmpeg's reference path doesn't make.
for s in scroll static; do
  ffmpeg -hide_banner -loglevel error -y -i $s.mov \
    -vf "setparams=color_primaries=bt709:color_trc=bt709:colorspace=bt709:range=tv,format=yuv420p" \
    -c:v hevc_videotoolbox -q:v 90 -g 30 -tag:v hvc1 ${s}_rec.mov
done
