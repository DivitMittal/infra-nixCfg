{
  devices.fiio.btr13 = {
    enable = true;
    # Verified read/write round-trip on slot user1 via forked fiioctl
    # (fix/btr13-interface-and-profile). 0.1 dB preamp and Q precision confirmed.
    eq = {
      preamp = -0.4;
      save = "user1";
      bands = [
        {
          freq = 65;
          gain = 0.0;
          q = 0.8;
          filter = "low-shelf";
        }
        {
          freq = 64;
          gain = 0.0;
          q = 0.71;
          filter = "peak";
        }
        {
          freq = 300;
          gain = -1.5;
          q = 1.2;
          filter = "peak";
        }
        {
          freq = 250;
          gain = 0.0;
          q = 0.71;
          filter = "peak";
        }
        {
          freq = 2700;
          gain = -3.0;
          q = 2.2;
          filter = "peak";
        }
        {
          freq = 1000;
          gain = 0.0;
          q = 0.71;
          filter = "peak";
        }
        {
          freq = 2000;
          gain = 0.0;
          q = 0.71;
          filter = "peak";
        }
        {
          freq = 4200;
          gain = -4.5;
          q = 2.5;
          filter = "peak";
        }
        {
          freq = 10000;
          gain = 1.5;
          q = 1.1;
          filter = "high-shelf";
        }
        {
          freq = 16000;
          gain = 0.0;
          q = 0.71;
          filter = "peak";
        }
      ];
    };
  };
}
