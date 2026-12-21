#!/usr/bin/env python3
"""Pair mounted devices with mount IDs, and check the open target of a drop."""
import json
import os
import subprocess
import sys


def table(key, *command):
    limit = 4 * 1024 * 1024
    with subprocess.Popen(["/usr/bin/timeout", "-k", "1", "8", *command],
                          stdout=subprocess.PIPE, stderr=subprocess.DEVNULL) as proc:
        data = proc.stdout.read(limit + 1)
        proc.stdout.close()
        if proc.wait() or len(data) > limit:
            raise ValueError("Incomplete device inventory")
    rows = json.loads(data)[key]
    if not isinstance(rows, list) or len(rows) > 4096 or not all(isinstance(r, dict) for r in rows):
        raise ValueError("Invalid device inventory")
    return rows


def discover():
    devices = table("blockdevices", "lsblk", "-J", "-l", "-p", "-o",
                    "PATH,PKNAME,TYPE,LABEL,MOUNTPOINT,HOTPLUG,DISK-SEQ,MAJ:MIN")
    if any(row.get("hotplug") for row in devices):
        mounts = table("filesystems", "findmnt", "-J", "-l", "-v", "-o", "ID,MAJ:MIN,SOURCE,TARGET")
        by_target = {}
        for mount in mounts:
            by_target.setdefault(mount.get("target"), []).append(mount)
        for device in devices:
            target = device.get("mountpoint")
            if not target or not target.startswith("/"):
                continue
            rows = by_target.get(target, [])
            if len(rows) == 1:
                mount = rows[0]
                number = mount["maj:min"]
                # Btrfs subvolumes can have an anonymous device number.
                if (number == device["maj:min"] or
                        (number.startswith("0:") and mount.get("source") == device["path"])):
                    device["mountId"] = str(mount["id"])
    return devices


def verify(fd, target, dev, disk, sequence, mount_id):
    # Check the inherited descriptor, not just the current pathname. After
    # validation the copy also stages and publishes through that descriptor.
    if not (sequence.isdecimal() and int(sequence) > 0 and mount_id.isdecimal()):
        return False
    with open(f"/proc/self/fdinfo/{fd}") as f:
        if not any(row.split() == ["mnt_id:", mount_id] for row in f):
            return False
    devices = discover()
    by_path = {row["path"]: row for row in devices}
    if len(devices) != len(by_path):
        return False
    device = by_path[dev]
    if device.get("mountpoint") != target or device.get("mountId") != mount_id:
        return False
    for _ in range(8):
        if not device.get("pkname"):
            break
        device = by_path[device["pkname"]]
    return (device["path"] == disk and device["type"] == "disk"
            and device["hotplug"] is True and not device.get("pkname")
            and str(device["disk-seq"]) == sequence
            and os.path.samestat(os.fstat(int(fd)), os.stat(target)))


if __name__ == "__main__":
    try:
        if len(sys.argv) == 1:
            output = json.dumps({"blockdevices": discover()})
            if len(output) > 4 * 1024 * 1024:
                sys.exit(1)
            print(output)
        elif not verify(*sys.argv[1:]):
            sys.exit(1)
    except (OSError, KeyError, ValueError, TypeError, subprocess.SubprocessError):
        sys.exit(1)
