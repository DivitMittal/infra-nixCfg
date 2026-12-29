{
  receiverAddress = "192.168.2.4";
  port = 40124;
  # Match the Windows playback endpoint and the Mac DAC to this rate. No
  # resampler is inserted on either end of the RTP link.
  rate = 44100;
  channels = 2;
  payloadType = 96;
}
