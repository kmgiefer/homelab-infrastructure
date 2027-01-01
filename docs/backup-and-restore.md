# Backup and restore

The backup contains the VM disk, libvirt domain and network definitions, and Terraform state. Terraform and Ansible source files are stored in Git. Terraform state can contain sensitive infrastructure details; keep the backup private and out of GitHub.

## Create a backup

Run on the libvirt host. Set `BACKUP_DIR` to a dated directory on the mounted external drive. Only root can open it, provided the drive's filesystem supports Linux permissions; FAT and exFAT do not:

```bash
BACKUP_DIR=/path/to/external-drive/homelab-backups/YYYY-MM-DD
sudo install -d -m 0700 "$BACKUP_DIR"
```

Shut down the guest cleanly and wait until libvirt reports `shut off`:

```bash
sudo virsh shutdown ubuntu-server-01
sudo virsh domstate ubuntu-server-01
```

The VM’s disk file is raw format despite its `.qcow2` filename. Convert it to a QCOW2 backup image:

```bash
sudo qemu-img convert -p -f raw -O qcow2 \
  /var/lib/libvirt/images/ubuntu-server.qcow2 \
  "$BACKUP_DIR/ubuntu-server-01.qcow2"
```

Save the libvirt definitions and Terraform state. Run this from the repository root:

```bash
sudo virsh dumpxml ubuntu-server-01 |
  sudo tee "$BACKUP_DIR/ubuntu-server-01.xml" >/dev/null

sudo virsh net-dumpxml default |
  sudo tee "$BACKUP_DIR/libvirt-default-network.xml" >/dev/null

sudo cp -a terraform-homelab/terraform/terraform.tfstate* "$BACKUP_DIR/"
```

Check the backup image, then restart the guest:

```bash
sudo qemu-img check "$BACKUP_DIR/ubuntu-server-01.qcow2"
sudo virsh start ubuntu-server-01
```

If a clean shutdown cannot complete and a force-stop is necessary, treat that copy as crash-consistent. After the next boot, check the guest and its services before relying on the copy.

## Restore the VM disk

This procedure restores the disk into the existing libvirt volume. Set `BACKUP_DIR` to the folder containing the backup:

```bash
BACKUP_DIR=/path/to/external-drive/homelab-backups/YYYY-MM-DD
```

Stop the VM and confirm it is off. Check the backup image, then convert it back to raw format in a directory that only root can open. `/var/tmp` needs up to 25 GiB free:

```bash
sudo virsh shutdown ubuntu-server-01
sudo virsh domstate ubuntu-server-01
sudo qemu-img check "$BACKUP_DIR/ubuntu-server-01.qcow2"

RESTORE_DIR=$(sudo mktemp -d /var/tmp/vm-restore.XXXXXX)
sudo qemu-img convert -p -f qcow2 -O raw \
  "$BACKUP_DIR/ubuntu-server-01.qcow2" \
  "$RESTORE_DIR/ubuntu-server-01.raw"
```

Upload the restored raw image into the existing libvirt volume. This overwrites the current VM disk:

```bash
sudo virsh vol-upload --pool default ubuntu-server.qcow2 \
  "$RESTORE_DIR/ubuntu-server-01.raw" --sparse
```

Start the VM and verify SSH and the Docker services:

```bash
sudo virsh start ubuntu-server-01
sudo virsh domstate ubuntu-server-01
```

Once the guest works, delete the temporary disk copy:

```bash
sudo rm -r -- "${RESTORE_DIR:?}"
```

Restore `terraform.tfstate` only if the current state file is missing or unusable, and keep it paired with the corresponding Terraform configuration. Restore the saved libvirt network or domain XML only if those definitions are missing from the host.

The backup image has passed an integrity check, and the guest recovered after the hard stop. The full restore procedure has not yet been rehearsed.
