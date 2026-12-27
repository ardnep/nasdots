{ lib, ... }:

let
  hub = "100.76.195.68";
  # Keep the original gallery UID. Never change ownership of the existing library.
  shares = {
    gallery = { fsid = 1; user = "immich"; uid = 2000; squash = "all_squash"; };
    media = { fsid = 2; user = "media"; uid = 2001; squash = "all_squash"; };
    # Map hub's root backup job to the owner. Other callers keep their own IDs.
    backups = { fsid = 3; user = "hub-backup"; uid = 2002; squash = "root_squash"; };
  };
  mounts = map (name: "/srv/nfs/${name}") (builtins.attrNames shares);
  export = name: share:
    let uid = toString share.uid;
    in "/srv/nfs/${name} ${hub}(rw,sync,fsid=${toString share.fsid},mountpoint,no_subtree_check,${share.squash},anonuid=${uid},anongid=${uid})";
in
{
  users.groups = lib.mapAttrs' (_: share:
    lib.nameValuePair share.user { gid = share.uid; }) shares;
  users.users = lib.mapAttrs' (_: share:
    lib.nameValuePair share.user {
      isSystemUser = true;
      uid = share.uid;
      group = share.user;
    }) shares;

  systemd.tmpfiles.rules = [
    "d /srv/nas/gallery 0700 immich immich -"
    "d /srv/nas/media 0700 media media -"
    "d /srv/nas/backups 0711 root root -"
    "d /srv/nas/backups/hub 0700 hub-backup hub-backup -"
  ] ++ map (dir: "d /srv/nas/media/${dir} 0750 media media -") [
    "library" "library/movies" "library/shows" "library/music"
    "downloads" "downloads/qbittorrent"
    # The Arr clients check their category paths before the first download.
    "downloads/qbittorrent/radarr" "downloads/qbittorrent/tv-sonarr"
    "downloads/slskd" "downloads/slskd-incomplete"
  ];

  # Separate NFSv4 pseudoroot: the personal SMB share is never part of it.
  fileSystems = lib.mapAttrs' (name: _: lib.nameValuePair "/srv/nfs/${name}" {
    device = "/srv/nas/${name}";
    fsType = "none";
    options = [ "bind" ];
    depends = [ "/srv/nas/${name}" ];
  }) shares;

  services.nfs = {
    settings.nfsd = { vers3 = "n"; vers4 = "y"; };
    server = {
      enable = true;
      exports = ''
        /srv/nfs ${hub}(ro,sync,fsid=0,no_subtree_check,all_squash)
        ${lib.concatStringsSep "\n" (lib.mapAttrsToList export shares)}
      '';
    };
  };
  systemd.services.nfs-server.unitConfig.RequiresMountsFor = mounts;
  systemd.services.nfs-mountd.unitConfig.RequiresMountsFor = mounts;
}
