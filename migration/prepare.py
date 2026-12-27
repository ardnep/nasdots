"""Populate the two new children of an installed tank, without repartitioning."""
from hashlib import file_digest
import json
import os
from pathlib import Path
from subprocess import check_output, run
import sys


def check(condition, message):
    if not condition:
        raise SystemExit(message)


def output(*args):
    return check_output(args, text=True).strip()


def provision(name):
    dataset = f"tank/{name}"
    target = Path("/srv/nas") / name
    spec = json.loads(output(
        "nix", "eval", "--offline", "--no-write-lock-file", "--json",
        f".#nixosConfigurations.vault.config.disko.devices.zpool.tank.datasets.{name}.options",
    ))
    if dataset not in output("zfs", "list", "-Ho", "name", "-r", "tank").splitlines():
        options = [v for key, value in spec.items() for v in ("-o", f"{key}={value}")]
        run(["zfs", "create", *options, dataset], check=True)
    for key, expected in dict(spec, encryptionroot="tank").items():
        value = output("zfs", "get", "-Ho", "value", key, dataset)
        if key == "acltype" and expected == "posixacl":
            expected = "posix"
        check(value == expected, f"{dataset}: unexpected {key}={value}")
    target.mkdir(mode=0o700, exist_ok=True)
    check(target.resolve() == target, "Unexpected mount path")
    if not target.is_mount():
        check(not any(target.iterdir()), f"Nonempty mount point: {target}")
        run(["mount", "-t", "zfs", dataset, target], check=True)
    check(output("findmnt", "-rn", "-M", target, "-o", "SOURCE") == dataset, "Wrong mount")
    return target


def main():
    os.umask(0o077)
    source, inventory = (Path(arg).resolve(strict=True) for arg in sys.argv[1:])
    os.chdir(Path(__file__).resolve().parents[1] / "nixos")
    check(os.geteuid() == 0 and output("hostname") == "ardnas", "Run on the original NAS as root")
    check(output("zpool", "get", "-Ho", "value", "health", "tank") == "ONLINE", "Check pool health")
    check(output("findmnt", "-rn", "-T", source, "-o", "SOURCE") == "tank/files", "Wrong source")
    check(output("findmnt", "-rn", "-M", "/srv/nas/immich", "-o", "SOURCE") == "tank/immich",
          "The gallery transition has already started")
    manifest = inventory.read_bytes()
    rows = [json.loads(line) for line in manifest.splitlines()]
    expected = dict(rows)
    check(len(expected) == len(rows) and len(rows) >= 189, "Incomplete desktop manifest")
    files = set()
    for path in source.rglob("*"):
        check(not path.is_symlink(), "Symlink in source")
        if path.is_file():
            files.add(str(path.relative_to(source)))
    check(files == expected.keys(), "Source differs from the verified inventory")
    provision("backups")
    media = provision("media")
    os.chown(media, 2001, 2001)
    media.chmod(0o700)
    library = media / "library"
    check(not library.is_symlink(), "Unexpected library path")
    library.mkdir(mode=0o750, exist_ok=True)
    for path in library.rglob("*"):
        check(not path.is_symlink() and (path.is_dir() or str(path.relative_to(library)) in expected),
              "Unexpected file in target library")
    print(f"Copying {len(rows)} files to tank/media; the gallery remains online.", flush=True)
    run(["rsync", "-rtpgoH", "--chown=2001:2001", "--chmod=D750,F640",
         "--info=progress2", "--no-inc-recursive", "--stats",
         str(source) + "/", str(library) + "/"], check=True)
    total = sum((source / rel).stat().st_size for rel in expected)
    verified = 0
    print("Verifying destination SHA-256 hashes...", flush=True)
    for index, (rel, checksum) in enumerate(rows, start=1):
        with (library / rel).open("rb") as stream:
            check(file_digest(stream, "sha256").hexdigest() == checksum, f"Mismatch: {rel}")
            verified += os.fstat(stream.fileno()).st_size
        print(f"\rVerified {index}/{len(rows)} files · {verified / 2**30:.2f} / "
              f"{total / 2**30:.2f} GiB ({verified / total:.1%})", end="", flush=True)
    print()
    record = Path("/var/lib/vault-migration")
    record.mkdir(mode=0o700, exist_ok=True)
    (record / "media.sha256").write_bytes(manifest)
    print(f"Verified all {len(rows)} files on tank/media against the desktop SHA-256 hashes.")


if __name__ == "__main__":
    main()
