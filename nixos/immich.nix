{ ... }:

{
  # Storage identity only; the Immich application runs on ardmini.
  users.groups.immich.gid = 2000;

  users.users.immich = {
    isSystemUser = true;
    uid = 2000;
    group = "immich";
  };

  # Manage the dataset root without recursively changing existing files.
  systemd.tmpfiles.settings."immich" = {
    "/srv/nas/immich".d = {
      # Match the standard NixOS Immich module's private media permissions.
      mode = "0700";
      user = "immich";
      group = "immich";
    };
  };

  # Dedicated export for ardmini; all client identities map to immich.
  services.nfs.server.exports = ''
    /srv/nas/immich 100.76.195.68(rw,sync,fsid=0,no_subtree_check,all_squash,anonuid=2000,anongid=2000)
  '';

  # Require the ZFS mount before exporting its contents.
  systemd.services.nfs-server.unitConfig.RequiresMountsFor = [
    "/srv/nas/immich"
  ];

  systemd.services.nfs-mountd.unitConfig.RequiresMountsFor = [
    "/srv/nas/immich"
  ];
}
