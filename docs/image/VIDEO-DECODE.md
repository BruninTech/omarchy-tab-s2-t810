# Hardware video decoding (MFC): feasibility

2026-10-29, read-only study, no device touched. `linux` = `src/linux-6.12`
(t715-bringup), `mfc/` = `linux/drivers/media/platform/samsung/s5p-mfc/`, `stock` =
`src/kernel_universal5433`. Firefox read on `mozilla-firefox/firefox` main, FFmpeg on master.

## Verdict

**No-go for YouTube in Firefox.** The 5433 MFC is a v8 block: H.264, VP8, MPEG-1/2/4, H.263, VC-1.
It cannot decode VP9 or AV1. HEVC sits in a separate block that mainline has no driver for. YouTube
could reach the MFC only with H.264 forced by an extension, and Firefox's V4L2 path would still
refuse this device (three blockers, §2). Forcing H.264 without the MFC moves CPU decode from VP9
(128 fps at 1080p) to H.264 (116 fps), which gains nothing.

**Optional (S): H.264 offload for mpv/GStreamer.** The kernel side is cheap. It saves CPU and
battery; smoothness is already fine (58-62 fps).

## 1. Kernel

- **Variant**: `mfc/s5p_mfc.c:1709` matches `samsung,exynos5433-mfc` to `mfc_drvdata_v8_5433`
  (`:1634`): MFC v8, one port, clocks pclk/aclk/aclk_xiu, firmware `s5p-mfc-v8.fw`. The stock kernel
  agrees: `ip_ver = <10>` (stock `arch/arm/boot/dts/exynos5433.dtsi:2181`) is `IP_VER_MFC_7A_0`,
  version 0x80 (stock `.../exynos/mfc/s5p_mfc_common.h:978-979`), `CONFIG_EXYNOS_MFC_V8=y`.
- **Codecs** (`mfc/s5p_mfc_dec.c:74-172`): H.264 (+MVC), H.263, MPEG-1/2/4, XviD, VC-1 and VP8 are
  enabled for v6 and later. HEVC (`:159`) and VP9 (`:168`) are `MFC_V10PLUS_BITS` only (v10/v12).
  The stock kernel has no VP9 anywhere in `drivers/media/platform/exynos/`. Its HEVC is a separate
  driver (`hevc/`, `hevc_fw.bin`); mainline only has `cmu_hevc` and `pd_hevc`. The decoder outputs
  NV12M/NV21M, two planes (`s5p_mfc_dec.c:46,53`). It also encodes H.264, MPEG-4, H.263 and VP8.
- **DT**: the node is already in `arm64/exynos/exynos5433.dtsi:1274-1285`: reg `0x152e0000`, SPI
  358, three `cmu_mfc` clocks, `iommus` = sysmmu_mfc_0/1, `pd_mfc`. It has no status, so it is
  enabled on our board. Compared with TM2, the board lacks
  `&cmu_mfc { assigned-clocks = <&cmu_mfc CLK_MOUT_ACLK_MFC_400_USER>; assigned-clock-parents = <&cmu_top CLK_ACLK_MFC_400>; };`
  (`exynos5433-tm2-common.dtsi:291-294`). Without it the mux can stay on oscclk
  (`clk-exynos5433.c:4177`).
- **No SysMMU and no reserved memory needed.** v8 is single-port (`regs-mfc-v8.h:124`). Without an
  IOMMU, `s5p_mfc_configure_common_memory()` (`s5p_mfc.c:1202`) preallocates 8 MiB from CMA for
  firmware and contexts, and frames come from vb2-dma-contig, i.e. the 256 MiB CMA. `IOMMU_API` is
  unset in our config (`EXYNOS_IOMMU` not set), so `iommus` is ignored. The DECON leak
  (`docs/hardware/IOMMU.md` §12) does not come into it. If EXYNOS_IOMMU returns, MFC
  attaches to its own SysMMUs, a path the driver supports (`:1263`). `memory-region` is optional in
  the binding.
- **Firmware**: linux-firmware ships `s5p-mfc-v8.fw` (WHENCE: `s5p-mfc.fw`, `-v6`, `-v6-v2`,
  `-v7`, `-v8`, `-v12`; no v10), the same file mainline uses for 5420 and 5433. It is loaded at
  first open (`s5p_mfc.c:840-850`), so a rootfs file is enough. The image ships no firmware
  package: extract the file as `image/rootfs/install-wifi.sh` does (probably `linux-firmware-other`;
  check with `pacman -F`).
- **Kconfig** (as in `arch/arm/configs/exynos_defconfig:191-208`): `MEDIA_SUPPORT=m`,
  `MEDIA_PLATFORM_SUPPORT=y`, `MEDIA_PLATFORM_DRIVERS=y`, `V4L_MEM2MEM_DRIVERS=y`,
  `VIDEO_SAMSUNG_S5P_MFC=m`. `MEDIA_SUPPORT` is unset today.

## 2. Userspace

**Firefox** compiles V4L2 in for `arm`, armv7h included (`toolkit/moz.configure:762-771`). It
would try `{h264,vp8,vp9,hevc,av1}_v4l2m2m` (`FFmpegVideoDecoder.cpp:3408-3425`; VP8/VP9 go
through bundled ffvpx unless `media.ffvpx.enabled=false`). Three separate blockers:

1. Its probe requires capture format `NV12` or `YV12` (`widget/gtk/GfxInfo.cpp:969-972`). MFC
   offers `NM12`/`NM21`, so Firefox treats V4L2 as unsupported.
2. It takes only `AV_PIX_FMT_DRM_PRIME` frames (`FFmpegVideoDecoder.cpp:238-251`), and only
   single-object NV12 (`FFmpegVideoFramePool.cpp:485-489`). Upstream FFmpeg's v4l2m2m decoders give
   plain system-memory frames (`libavcodec/v4l2_m2m_dec.c:66`, no hw_configs); DRM-PRIME output is
   a Raspberry Pi fork patch. NV12M is also two buffers per frame.
3. Hardware decoding requires EGL and DMABUF (`gfx/thebes/gfxPlatformGtk.cpp:233-249`). DMABUF is
   turned off when WebGL is not on hardware (`:208-216`). The whole path is EGL zero-copy, which is
   untested under SWGL.

**mpv** `--hwdec=v4l2m2m-copy` uses FFmpeg's `h264_v4l2m2m`, which maps NV12M to NV12
(`v4l2_fmt.c:65-66`). Frames are copied to RAM and then drawn by mpv's GPU VO, independent of
Firefox and SWGL. Each frame copies about 3 MiB out of an uncached CMA mapping. Check that Arch's
ffmpeg has the wrappers (`ffmpeg -decoders | grep v4l2m2m`).

**GStreamer** (`gst-plugins-good` v4l2): `v4l2h264dec`/`v4l2vp8dec` with dmabuf output. MFC
buffers are CMA-contiguous, so the exynos-drm import should pass without the SysMMU. Panfrost's
NV12 import is unverified.

## 3. Gain for YouTube

The 5433 MFC does not decode VP9, and VP9 is what YouTube serves with AV1 off. **Firefox gains
nothing.** A forcing extension (h264ify) gets `avc1` up to 1080p, but Firefox still decodes it on
the CPU, slightly slower than VP9. The only real win is mpv + yt-dlp on `avc1`: VP9 1080p30
decode costs about 1.3 cores today (benchmark), which would move off the CPU, minus the copy
cost.

## 4. Recommendation

- **Firefox/YouTube: no-go.** Effort L+: patch FFmpeg (DRM-PRIME), the Firefox probe and frame
  pool (NV12M), and move off SWGL. Even then it would be H.264 only.
- **mpv/GStreamer H.264: optional, S, after the GPU work.**
  1. Add the Kconfig fragment (module) and the board's `&cmu_mfc` clock parent.
  2. Put `s5p-mfc-v8.fw` in `/usr/lib/firmware/`, sha256-pinned.
  3. Check on the device: `dmesg | grep -i mfc` ("preallocated 8 MiB"), the `s5p-mfc-dec`/`-enc`
     nodes, `v4l2-ctl --list-formats-out`. Compare `ffmpeg -c:v h264_v4l2m2m -i 1080p.mp4 -f null -`
     with software decode: fps and CPU.
  4. mpv: `hwdec=v4l2m2m-copy`, `hwdec-codecs=h264,vp8,mpeg2video,mpeg4`,
     `ytdl-format=bestvideo[vcodec^=avc1][height<=1080]+bestaudio`. Measure CPU, panel fps and
     `CmaFree`.
  5. Optionally try GStreamer zero-copy to `waylandsink`.

**Risks**:

- CMA pressure. FFmpeg's defaults of 20 capture and 16 output buffers take about 60-110 MiB at
  1080p, out of 256 MiB shared with scanout. Cap them with `num_capture_buffers` and
  `num_output_buffers`.
- The MFC has never run on this board (pd_mfc, clocks, firmware timeouts). As a module it can be
  blacklisted.
- The driver is old: a 2025 Samsung series calls it outdated.
- The copy cost in `-copy` mode.

## In the 64-bit image

User space configuration (ported from upstream's `t715` 2026-11-28 tree to `t810`, offline-verified via `arm64/tests/video/run.sh`; physical playback on SM-T810 awaits first boot). Step 1 (the
`s5p-mfc` module and the board's `&cmu_mfc` clock parent) is in the `t810` kernel patch series.

- **Firmware.** `install-mfc.sh` (Dockerfile step 4, so in both images) takes `s5p-mfc-v8.fw`
  from Arch Linux ARM's signed `linux-firmware-other` (20261124-1), as `install-wifi.sh` takes
  the Wi-Fi's: pacman downloads the package and checks its signature, the package is not
  installed. `/usr/lib/firmware/s5p-mfc-v8.fw` is 360576 bytes, sha256
  `172f80840891c51c2c1e66f93eef35ce15c6c738a0050f1e26da9c6f9908fe5d`, the same bytes as
  linux-firmware upstream's file; any other file stops the build. Its licence goes to
  `/usr/share/licenses/linux-firmware-other/LICENSE.s5p-mfc`. The MANIFEST records both, the
  smoke check checks the pin.
- **mpv**, with ffmpeg, v4l-utils (`v4l2-ctl`) and yt-dlp, comes with Omarchy's base list.
  `/etc/mpv/t810-video.conf` (overlay) sets `hwdec=v4l2m2m-copy`,
  `hwdec-codecs=h264,vp8,mpeg2video,mpeg4`,
  `ytdl-format=bestvideo[vcodec^=avc1][height<=1080]+bestaudio/best` and
  `vd-lavc-o=num_output_buffers=6`. mpv 0.42 reads one system-wide file, `/etc/mpv/mpv.conf`,
  which omarchy-settings ships with `hwdec=auto-safe` (a list without V4L2 decoders):
  `configure-omarchy.sh` ends it with `include=/etc/mpv/t810-video.conf`. omarchy-settings is
  held by IgnorePkg, so no upgrade drops the line; `~/.config/mpv/mpv.conf` still overrides it.
- **Buffers.** Of the two caps in the risks above, only the bitstream one is set. FFmpeg's
  `h264_v4l2m2m` asks for 16 output buffers of width x height x 3/4 bytes, about 1.5 MiB at
  1080p (under v8's 3 MiB CPB limit): 6 keep about 9 MiB of CMA instead of 24. The frame buffers
  stay at FFmpeg's 20: in mainline 6.12, `s5p_mfc_queue_setup()` (`mfc/s5p_mfc_dec.c`) puts the
  capture count between the stream's DPB count (`pb_count`) and `pb_count + 5` whatever is asked,
  and `s5p_mfc_ctx_ready()` decodes only while `pb_count` buffers are queued. FFmpeg's 20 thus
  already mean `pb_count + 5`; a lower number only removes frames mpv can hold, and the decoder
  stalls (FFmpeg then warns "All capture buffers returned to userspace"). mpv passes `vd-lavc-o`
  to every decoder: a software decode prints `AVOption 'num_output_buffers' not found.` once.
- **GStreamer**'s core and libraries come with the GTK applications (Nautilus, Loupe, the
  portals). `packages.extra` adds `gst-plugins-good`, whose video4linux2 plugin registers
  `v4l2h264dec`, `v4l2vp8dec`, ... when it finds the MFC's decoder node. `h264parse`, the
  second element a pipeline from an MP4 file needs, is already in the image: it belongs to
  the `videoparsersbad` plugin, and on Arch Linux ARM that plugin ships in
  `gst-plugins-bad-libs`, which gtk4 pulls in (checked in the image: `pacman -Ql
  gst-plugins-bad-libs | grep videoparsersbad`). The 2026-10-29 study's claim that
  gst-plugins-bad is missing held no more at the 1.28.9 plugin split, and `gst-plugins-bad`
  itself would not help: on aarch64 the package's file list has no h264parse, and installing
  it would pull 24 packages — 5.2 MiB downloaded, 24.4 MiB installed (measured 2026-11-28
  with `pacman -Sp --print-format '%n %s' gst-plugins-bad` against the image's package set,
  plus the `Installed Size` of each) for codecs nothing on the tablet uses. So nothing is
  added for it. On a stock Omarchy without gst-plugins-bad-libs, one line installs what the
  parsers need: `sudo pacman -S --asdeps gst-plugins-bad-libs`.

**On the tablet**, as the user (the video group, no root):

1. `t810-video-check` prints whether `s5p_mfc` is loaded and the driver bound, the firmware's
   size and sha256 against the pin, the V4L2 nodes named `s5p-mfc` (`s5p-mfc-dec`,
   `s5p-mfc-enc`), `v4l2-ctl --list-formats-out` of the decoder, `CmaFree` and `CmaTotal`,
   FFmpeg's V4L2 decoders, mpv's include and GStreamer's `v4l2h264dec` and `h264parse`. A
   missing part or tool is a "not present" line, and the exit status stays 0.
2. `t810-video-check --bench 1080p.mp4` decodes the file with FFmpeg twice, `-c:v h264_v4l2m2m`
   and software (video only, `-f null -`), and prints frames, wall time, fps and CPU seconds of
   each; with GStreamer's elements present it also runs the MP4 pipeline
   `filesrc ! qtdemux ! h264parse ! v4l2h264dec ! fakesink` and prints the same figures
   (frames are fakesink's chain messages, the wall time gst-launch's "Execution ended", the
   CPU seconds the utime+stime of gst-launch sampled in `/proc`); exit 1 when a decode fails.
3. The same pipeline by hand:
   `gst-launch-1.0 filesrc location=1080p.mp4 ! qtdemux ! h264parse ! v4l2h264dec ! videoconvert ! waylandsink`
   (add `videoconvert` for a sink; `fakesink` instead of it for a bench).
4. `mpv 1080p.mp4` says "Using hardware decoding (v4l2m2m-copy)." when the MFC decodes; watch
   `grep Cma /proc/meminfo` while it plays. `sudo dmesg | grep -i mfc` shows the driver's side.

Off-device tests: `bash arm64/tests/video/run.sh` (the tool on fake roots with stubbed `lsmod`,
`v4l2-ctl`, `ffmpeg`, `gst-inspect-1.0`, `gst-launch-1.0`; the drop-in's keys; the firmware pin;
`gst-plugins-good` in packages.extra, `gst-plugins-bad` not).

## Sources

- linux-firmware WHENCE: https://gitlab.com/kernel-firmware/linux-firmware/-/raw/main/WHENCE
- 5433 MFC patch: https://spinics.net/lists/linux-samsung-soc/msg56184.html
- Firefox V4L2 (bug 1833354): https://bugzilla.mozilla.org/show_bug.cgi?id=1833354
- Exynos MFC codec list (LibreELEC): https://libreelec.wiki/hardware/samsung-exynos
- New Exynos-MFC driver series (2025): https://patchew.org/linux/20250930040348.3702923-1-h.dewangan@samsung.com
