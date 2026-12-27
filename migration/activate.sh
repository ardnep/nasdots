#!/usr/bin/env bash
# Run only after hub's final database dump and NFS unmount.
set -euo pipefail
test "$EUID" = 0
test "$(hostname)" = ardnas
test "$(tailscale ip -4)" = 100.90.36.24
test "$(zpool get -Ho value health tank)" = ONLINE
test "$(findmnt -rn -M /srv/nas/immich -o SOURCE)" = tank/immich
test -f /srv/nas/immich/library/.immich
test -s /var/lib/vault-migration/media.sha256
cmp /var/lib/vault-migration/media.sha256 /home/ardnep/.local/share/ardmini-move/media.sha256
for dataset in files media backups; do
  test "$(findmnt -rn -M "/srv/nas/$dataset" -o SOURCE)" = "tank/$dataset"
done
if zfs list -H tank/gallery >/dev/null 2>&1; then
  echo 'tank/gallery already exists; aborting.' >&2
  exit 1
fi
cd /etc/nixos
nix build --no-link --no-write-lock-file .#nixosConfigurations.vault.config.system.build.toplevel
systemctl stop nfs-server.service
trap 'systemctl start srv-nas-immich.mount nfs-server.service' ERR
zfs snapshot "tank/immich@before-gallery-$(date -u +%Y%m%dT%H%M%SZ)"
systemctl stop srv-nas-immich.mount
zfs rename tank/immich tank/gallery
trap - ERR
nixos-rebuild switch --flake .#vault
systemctl start srv-nas-gallery.mount srv-nas-media.mount srv-nas-backups.mount
systemd-tmpfiles --create --prefix=/srv/nas/media --prefix=/srv/nas/backups --prefix=/srv/nas/gallery
systemctl start nfs-server.service
for dataset in gallery media backups; do
  test "$(findmnt -rn -M "/srv/nfs/$dataset" -o SOURCE)" = "tank/$dataset"
done
test -f /srv/nfs/gallery/library/.immich
exportfs -v
systemctl is-active nfs-server.service sanoid.timer
zfs list -o name,used,encryptionroot,mounted -r tank
