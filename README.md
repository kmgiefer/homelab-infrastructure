# Homelab Infrastructure

A small infrastructure-as-code homelab built with Terraform, KVM/libvirt, Ansible, Docker, Uptime Kuma, and Prometheus.

## Architecture

```mermaid
flowchart LR
    Mac[Admin workstation]
    Host[Ubuntu Server host<br/>KVM/QEMU and libvirt]
    Terraform[Terraform]
    Ansible[Ansible]
    VM[Ubuntu Server VM]
    Docker[Docker Engine and Compose]
    Kuma[Uptime Kuma]
    Prometheus[Prometheus]
    VMExporter[Node Exporter<br/>VM metrics]
    HostExporter[Node Exporter<br/>Host metrics]

    Mac -->|SSH administration| Host
    Mac -->|SSH tunnel through host| VM
    Terraform -->|libvirt provider| Host
    Host -->|KVM/QEMU and libvirt NAT| VM
    Ansible -->|Local host configuration| HostExporter
    Ansible -->|SSH configuration| VM
    VM --> Docker
    Docker --> Kuma
    Docker --> Prometheus
    Docker --> VMExporter
    Host --> HostExporter
    Kuma -->|TCP availability checks| Host
    Kuma -->|TCP availability checks| VM
    Prometheus -->|Scrapes VM metrics| VMExporter
    Prometheus -->|Scrapes host metrics over libvirt bridge| HostExporter
```

Terraform manages the VM definition and its storage. Ubuntu is installed on the disk by hand. Ansible configures Node Exporter on the virtualization host and uses SSH to configure the guest and deploy its Docker services. Prometheus collects metrics from both the VM and the host. Uptime Kuma checks TCP availability on the host and guest.

## Screenshots

These come from a local demo of the same Uptime Kuma and Prometheus versions, with placeholder names and addresses. They do not show the live homelab.

**Uptime Kuma** checks TCP services on the host and the VM:

![Uptime Kuma dashboard with three TCP monitors, all up](docs/images/uptime-kuma.png)

**Prometheus** scrapes itself, the VM, and the host:

![Prometheus target health page with the libvirt-host, prometheus, and ubuntu-vm targets up](docs/images/prometheus-targets.png)

## Technology

| Layer | Technology | Purpose |
| --- | --- | --- |
| Virtualization host | Ubuntu Server, KVM, QEMU, libvirt | Runs and manages the VM |
| Infrastructure provisioning | Terraform, `dmacvicar/libvirt` provider | Defines the VM and disk |
| Configuration management | Ansible | Configures the host exporter and guest |
| Container runtime | Docker Engine and Docker Compose | Runs monitoring services in the VM |
| Availability monitoring | Uptime Kuma | Checks host and guest TCP services |
| Metrics collection | Prometheus and Node Exporter | Collects host and VM metrics |

## Repository layout

```text
homelab-infrastructure/
├── .github/workflows/
│   └── validate.yml
├── ansible-homelab/
│   ├── ansible.cfg
│   ├── inventory/
│   │   └── hosts.example.yml
│   ├── playbooks/
│   │   ├── base.yml
│   │   ├── docker.yml
│   │   ├── monitoring.yml
│   │   └── files/
│   │       ├── prometheus/
│   │       │   ├── compose.yaml
│   │       │   └── prometheus.yml.j2
│   │       └── uptime-kuma/
│   │           └── compose.yaml
│   └── requirements.yml
├── docs/
│   ├── backup-and-restore.md
│   └── images/
├── terraform-homelab/
│   └── terraform/
│       ├── .terraform.lock.hcl
│       ├── main.tf
│       └── providers.tf
├── LICENSE
└── README.md
```

## Current deployment

- One Ubuntu Server guest, managed as a libvirt domain.
- A 25 GiB virtual disk in the default libvirt storage pool.
- The guest uses libvirt’s default NAT network and a persistent libvirt DHCP reservation.
- Ansible installs Docker Engine and Compose in the guest.
- Uptime Kuma runs in Docker Compose and stores its application data in a named volume.
- Prometheus runs in Docker Compose with up to seven days of retention and a 1 GB storage cap.
- Node Exporter runs in the VM and reports the guest’s CPU, memory, filesystem, and network metrics.
- Ansible installs Node Exporter on the virtualization host and binds it to the libvirt bridge interface.
- Prometheus scrapes itself, the VM exporter, and the host exporter. Ansible generates the host target from gathered facts, so its private address is not hardcoded in the repository.
- The Kuma and Prometheus web interfaces are bound to the VM’s loopback interface and accessed through an SSH tunnel. No router port forwarding is configured.

## Prerequisites

On the virtualization host:

- An x86_64 Ubuntu Server installation with KVM/QEMU and libvirt, including the `default` storage pool and NAT network (`virbr0`).
- A user with sudo access who can manage `qemu:///system`, usually through the `libvirt` group.
- Terraform 1.17 or later.
- Ansible, tested with ansible-core 2.22.
- An Ubuntu Server ISO for installing the guest.

The VM uses the `pc-i440fx-10.2` machine type. If your QEMU version does not offer it, change `type_machine` in `main.tf` to one listed by `qemu-system-x86_64 -machine help`.

## First-time setup

Run these steps on the virtualization host.

### 1. Create the VM

```bash
cd terraform-homelab/terraform
terraform init
terraform plan
terraform apply
```

Terraform creates a **blank** disk and a VM that boots from it. It does not install an operating system.

### 2. Install Ubuntu in the VM

Attach the Ubuntu Server ISO with a libvirt tool such as `virt-manager`, boot from it, and install Ubuntu with the OpenSSH server enabled. Then detach the ISO and run `terraform plan` to check that the VM matches the configuration again.

Add a DHCP reservation for the guest to the libvirt `default` network, and make sure the host can connect to the guest by SSH key. Connect once by hand and verify the host key, because Ansible's host key checking is enabled.

### 3. Create your inventory

```bash
cd ansible-homelab
cp inventory/hosts.example.yml inventory/hosts.yml
```

Edit `hosts.yml` with the guest's address, login, and time zone. Git ignores this file.

### 4. Configure the guest and monitoring

`ansible.cfg` uses `sudo.ws` for privilege escalation. If your systems do not have that command, change `become_exe` to `sudo`.

```bash
ansible-galaxy collection install -r requirements.yml
ansible-playbook playbooks/base.yml --ask-become-pass
ansible-playbook playbooks/docker.yml --ask-become-pass
ansible-playbook playbooks/monitoring.yml --ask-become-pass
```

`--ask-become-pass` takes one password, so the monitoring playbook expects the same sudo password on the host and the guest.

The Docker playbook installs Docker Engine and Compose from Docker’s official Ubuntu package repository. The monitoring playbook configures Node Exporter on the host, then deploys Uptime Kuma, Prometheus, and the VM’s Node Exporter.

## Making changes

Check Terraform changes from `terraform-homelab/terraform`, and review the plan before applying it:

```bash
terraform fmt -check
terraform validate
terraform plan
```

The VM disk has `prevent_destroy` set, so Terraform refuses any plan that would delete it.

GitHub Actions checks Terraform formatting and validity, Ansible syntax and lint rules, and the Compose files, and scans the Git history for secrets. It does not connect to the homelab.

## Accessing the web interfaces

From the admin workstation, open an SSH tunnel through the virtualization host to the VM:

```bash
ssh -N \
  -J <user>@<host-lan-address> \
  -L 3001:127.0.0.1:3001 \
  -L 9090:127.0.0.1:9090 \
  <user>@<guest-reserved-ip>
```

Keep the tunnel open, then visit:

- Uptime Kuma: [http://localhost:3001](http://localhost:3001)
- Prometheus: [http://localhost:9090](http://localhost:9090)

In Prometheus, check **Status → Targets** to confirm the `libvirt-host` and `ubuntu-vm` targets are up.

## Metrics

Prometheus scrapes the VM’s Node Exporter and the host’s Node Exporter every 30 seconds. The host exporter listens on the libvirt bridge address so the VM can reach it. Ansible gathers that address and renders it into the Prometheus configuration on the VM at deployment time.

Node Exporter reports CPU, memory, filesystem, and network metrics. The VM exporter reads the guest filesystem read-only. Prometheus data is retained for up to seven days, with a 1 GB size limit.

## Security

- **Web interfaces:** Uptime Kuma and Prometheus listen only on the VM's loopback interface. Prometheus has no login, so anyone with a shell on the VM can query it. Create the Uptime Kuma admin account right after deployment.
- **Host metrics:** the host's Node Exporter listens on the libvirt bridge without authentication or encryption. Any VM on that network can read it. Restrict port 9100 with a firewall if you run VMs you do not trust.
- **Containers:** all services run with `no-new-privileges`. Prometheus and Node Exporter also drop all Linux capabilities. Node Exporter can read the guest filesystem, subject to file permissions, and shares the guest's network and process namespaces.
- **VM console:** VNC listens only on the host's loopback interface.
- **Private files:** Git ignores Terraform state, variable files, the real inventory, and common key files. Terraform state is stored locally and unencrypted, so keep it and its backups private.

## Backup and restore

A manual backup is stored on an external drive. The backup image passed an integrity check; a full restore has not yet been tested.

See the [backup and restore runbook](docs/backup-and-restore.md).

## Roadmap

- Rehearse a full restore from backup.
- Automate the guest operating system installation.
- Add a Grafana dashboard for host and VM metrics.

## License

[MIT](LICENSE)
