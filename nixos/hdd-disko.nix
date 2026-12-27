{ lib, ... }:

let
  dataset = name: {
    type = "zfs_fs";
    mountpoint = "/srv/nas/${name}";
    options = {
      mountpoint = "legacy";
      acltype = "posixacl";
      xattr = "sa";
    } // lib.optionalAttrs (name == "media") { recordsize = "1M"; };
  };
  snapshots = daily: monthly: {
    inherit daily monthly;
    hourly = 0;
    yearly = 0;
    autosnap = true;
    autoprune = true;
  };

  mkHdd = device: {
    type = "disk";
    inherit device;

    content = {
      type = "gpt";

      partitions.zfs = {
        size = "100%";
        type = "BF01";

        content = {
          type = "zfs";
          pool = "tank";
        };
      };
    };
  };
in
{
  disko.devices = {
    disk = {
      hdd1 = mkHdd
        "/dev/disk/by-id/ata-ST8000VN004-3CP101_WWZBB0P9";

      hdd2 = mkHdd
        "/dev/disk/by-id/ata-ST8000VN004-3CP101_WWZBAFYF";
    };

    zpool.tank = {
      type = "zpool";
      mode = "mirror";

      options.ashift = "12";

      rootFsOptions = {
        mountpoint = "none";
        canmount = "off";
        compression = "lz4";
        atime = "off";

        encryption = "aes-256-gcm";
        keyformat = "raw";
        keylocation = "file:///var/lib/zfs/keys/tank-files.key";
      };

      datasets = lib.genAttrs [ "files" "gallery" "media" "backups" ] dataset;
    };
  };

  services.sanoid = {
    enable = true;
    datasets = {
      "tank/files" = snapshots 30 12;
      "tank/gallery" = snapshots 30 12;
      "tank/media" = snapshots 7 0;
      "tank/backups" = snapshots 30 0;
    };
  };
}
