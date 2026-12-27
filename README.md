# vault

NixOS storage server. Build from `nixos/` with `nixos-rebuild build --flake .#vault`
and deploy with `sudo nixos-rebuild switch --flake .#vault`.

| ZFS dataset | Access | Daily / monthly snapshots |
| --- | --- | --- |
| `tank/files` | SMB `files` | 30 / 12 |
| `tank/gallery` | hub `:/gallery` (UID 2000) | 30 / 12 |
| `tank/media` | hub `:/media` (UID 2001) | 7 / 0 |
| `tank/backups` | hub `:/backups/hub` (UID 2002) | 30 / 0 |

`hdd-disko.nix` describes the encrypted mirror and child datasets. Preserve the
pool key separately. Never repartition existing disks to apply a dataset change.
The NFSv4 root contains only bind mounts of the three exported datasets. Exports
are restricted to hub's Tailscale IP. Keep the gallery's numeric identity and
the existing ZFS host ID across host renames.

## Backup access

Gallery and media use `all_squash` to share a single identity per library.
Only `:/backups` uses `root_squash,anonuid=2002,anongid=2002`. Hub's
root backup and recovery jobs run as `hub-backup` on vault. Ordinary hub
users keep their own IDs and cannot enter `hub/` (0700) or read or replace
its archive (0600). NFS `sec=sys` trusts hub to supply user IDs. Reserve
2002:2002 on both machines and never assign it to an application.

For the change from `all_squash`, switch hub to reserve the ID, then switch
vault when no backup is running. NFS may pause briefly during activation.
Check `sudo exportfs -v` on vault. On hub, run a fresh backup with
`sudo systemctl start homelab-backup.service`. Verify `sudo stat` works on
`/srv/backups/hub/homelab.tar.zst` and an ordinary `ls /srv/backups/hub`
gets `Permission denied`. Reverting vault to `all_squash` would restore
access for every hub account.

## One-time transition from `tank/immich`

Before the outage, create `media` and `backups` from the installed flake's
Disko properties. The one-time preparation script expects a private staging
directory on `tank/files` and a verified JSON-lines inventory containing
`[relativePath, sha256]` for every file. It checks the encrypted mounts and
compares the destination to the original hashes. From the root of this checkout:

```sh
python=$(nix build --no-link --print-out-paths ./nixos#nixosConfigurations.vault.pkgs.python3)
sudo "$python/bin/python3" migration/prepare.py \
  /srv/nas/files/.ardmini-move-20261227/library \
  "$HOME/.local/share/ardmini-move/media.sha256"
```

After hub's `migration/freeze.sh` confirms its final dump and unmount, run
`sudo bash migration/activate.sh` on the NAS. This stops NFS, snapshots the
original dataset, renames it in place, switches NixOS and verifies the new
exports. Check the output of `findmnt`, `exportfs -v` and `zfs list` before
switching hub. For rollback, first disconnect clients, unmount the binds and
legacy mounts, reverse the rename and reactivate the matching previous host
configurations. Restore a matching database if new photos have already arrived.

Sanoid runs hourly to schedule and prune the above snapshots. Check
`systemctl status sanoid.timer` and `zfs list -t snapshot`. The mirror and
these snapshots share a failure domain; keep a separate encrypted offsite copy.
