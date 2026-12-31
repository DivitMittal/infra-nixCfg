# Receives L2's Windows WASAPI loopback audio stream over the wired LAN:
#   L2 -> RTP L24 (44.1 kHz, stereo, payload 96) -> UDP 192.168.2.4:40124
#
# Recovered from the Dec 9 jcode session after the earlier unmanaged
# LaunchAgent's store path was garbage-collected. Gated to L1 because ASL1
# imports hosts/darwin/L1/services too.
{
  config,
  lib,
  pkgs,
  ...
}: let
  listenAddress = "192.168.2.4";
  listenPort = 40124;

  gstPluginPath = lib.makeSearchPath "lib/gstreamer-1.0" [
    pkgs.gst_all_1.gstreamer.out # core plugins (fdsink); the default output is bin
    pkgs.gst_all_1.gst-plugins-base
    pkgs.gst_all_1.gst-plugins-good
  ];

  receiverScript = pkgs.writeShellScript "desk-audio-receiver" ''
    set -eu
    export GST_PLUGIN_SYSTEM_PATH_1_0=${lib.escapeShellArg gstPluginPath}
    unset GST_PLUGIN_PATH GST_PLUGIN_PATH_1_0

    work=$(/usr/bin/mktemp -d)
    decoder=
    player=
    cleanup() {
      if [[ -n "$decoder" ]]; then kill "$decoder" 2>/dev/null || true; fi
      if [[ -n "$player" ]]; then kill "$player" 2>/dev/null || true; fi
      /bin/rm -f "$work/pcm"
      /bin/rmdir "$work"
    }
    trap cleanup EXIT
    trap 'exit 0' HUP INT TERM
    /usr/bin/mkfifo "$work/pcm"

    # Keep the network decoder independent from Core Audio's playback clock.
    # Normalize network-endian PCM to float, which can represent all 24 bits.
    ${pkgs.gst_all_1.gstreamer.bin}/bin/gst-launch-1.0 -q \
      udpsrc address=${listenAddress} port=${toString listenPort} reuse=false caps='application/x-rtp,media=(string)audio,encoding-name=(string)L24,clock-rate=(int)44100,channels=(int)2,encoding-params=(string)2,payload=(int)96' \
      ! rtpjitterbuffer latency=15 drop-on-latency=true \
      ! rtpL24depay \
      ! audioconvert dithering=none \
      ! 'audio/x-raw,format=(string)F32LE,layout=(string)interleaved,rate=(int)44100,channels=(int)2' \
      ! fdsink fd=1 sync=false > "$work/pcm" &
    decoder=$!

    # Use libavformat's PCM demuxer instead of mpv's fixed 125 ms rawaudio
    # reads. The wire format is known, so there is nothing to probe.
    ${pkgs.mpv}/bin/mpv --no-config --no-video --no-input-terminal --cache=no \
      --stream-buffer-size=4096 --audio-buffer=0.03 \
      --ao=coreaudio --audio-format=float --audio-samplerate=44100 \
      --demuxer=lavf --demuxer-lavf-format=f32le \
      --demuxer-lavf-o=sample_rate=44100,ch_layout=2c \
      --demuxer-lavf-probe-info=no --demuxer-lavf-buffersize=4096 \
      --demuxer-thread=no - < "$work/pcm" &
    player=$!
    wait -n "$decoder" "$player"
  '';
in {
  config = lib.mkIf (config.hostSpec.hostName == "L1") {
    launchd.user.agents.desk-audio-receiver.serviceConfig = {
      ProgramArguments = [(toString receiverScript)];
      LimitLoadToSessionType = "Aqua";
      RunAtLoad = true;
      KeepAlive = true;
      ThrottleInterval = 10;
      StandardErrorPath = "/tmp/desk-audio-receiver.err.log";
    };
  };
}
