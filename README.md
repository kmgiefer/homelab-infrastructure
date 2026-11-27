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

Terraform manages the VM and its storage. Ansible configures Node Exporter on the virtualization host and uses SSH to configure the guest and deploy its Docker services. Prometheus collects metrics from both the VM and the host. Uptime Kuma checks TCP availability on the host and guest.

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
├── ansible-homelab/
│   ├── inventory/
│   │   └── hosts.yml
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
└── terraform-homelab/
    └── terraform/
        ├── main.tf
        └── .terraform.lock.hcl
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

## Managing the infrastructure

Run Terraform from `terraform-homelab/terraform`:

```bash
terraform init
terraform fmt -check
terraform validate
terraform plan
```

Review the plan before applying infrastructure changes.

Run Ansible from `ansible-homelab` on the virtualization host. The inventory uses a local connection for host monitoring and SSH for guest configuration:

```bash
ansible-galaxy collection install -r requirements.yml
ansible-playbook playbooks/base.yml --ask-become-pass
ansible-playbook playbooks/docker.yml --ask-become-pass
ansible-playbook playbooks/monitoring.yml --ask-become-pass
```

The Docker playbook installs Docker Engine and Compose from Docker’s official Ubuntu package repository. The monitoring playbook configures Node Exporter on the host, then deploys Uptime Kuma, Prometheus, and the VM’s Node Exporter.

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

## Backup and restore

A manual backup is stored on an external drive. The backup image passed an integrity check; a full restore has not yet been tested.

See the [backup and restore runbook](docs/backup-and-restore.md).

## Roadmap

- Add automated Terraform and Ansible validation to the repository.
- Add a Grafana dashboard for host and VM metrics.
