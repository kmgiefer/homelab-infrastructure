# The disk is raw format. Its name keeps the original .qcow2 suffix because
# renaming it would replace the volume.
resource "libvirt_volume" "ubuntu_disk" {
  name          = "ubuntu-server.qcow2"
  pool          = "default"
  capacity      = 26843545600
  capacity_unit = "bytes"

  target = {
    format = {
      type = "raw"
    }
  }

  # Refuse any plan that would delete the VM's data.
  lifecycle {
    prevent_destroy = true
  }
}

resource "libvirt_domain" "ubuntu" {
  name        = "ubuntu-server-01"
  type        = "kvm"
  memory      = 2048
  memory_unit = "MiB"
  vcpu        = 2
  running     = true

  depends_on = [libvirt_volume.ubuntu_disk]

  os = {
    type         = "hvm"
    type_arch    = "x86_64"
    type_machine = "pc-i440fx-10.2"
    boot_devices = [
      { dev = "hd" }
    ]
  }

  devices = {
    disks = [
      {
        device = "disk"
        source = {
          file = {
            file = "/var/lib/libvirt/images/ubuntu-server.qcow2"
          }
        }
        target = {
          dev = "sdb"
          bus = "sata"
        }
      },
    ]

    interfaces = [
      {
        model = {
          type = "virtio-transitional"
        }
        source = {
          network = {
            network = "default"
          }
        }
      }
    ]

    serials = [
      {
        target = {
          type = "isa-serial"
          port = 0
        }
      }
    ]

    consoles = [
      {
        target = {
          type = "serial"
          port = 0
        }
      }
    ]

    graphics = [
      {
        vnc = {
          auto_port = true
          listen    = "127.0.0.1"
        }
      }
    ]
  }
}
