{ ... }:

{
  services.nfs.server.enable = true;

  # Serve NFSv4 only.
  services.nfs.settings.nfsd = {
    vers3 = "n";
    vers4 = "y";
  };
}
