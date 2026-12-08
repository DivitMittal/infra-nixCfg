{
  hostname = "M1";
  # Leave Android's system DNS alone. Shellscaled only intercepts MagicDNS names.
  magicDNS = true;
  # Reach the home LAN (T3's services, .lan names) through T1's subnet route.
  acceptRoutes = true;
}
