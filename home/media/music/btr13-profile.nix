{
  devices.fiio.btr13 = {
    enable = true;
    # Flat until the first hardware read (`fiioctl peq show`) is compared
    # with the device display. Fill bands here once that matches.
    eq.bands = [];
  };
}
