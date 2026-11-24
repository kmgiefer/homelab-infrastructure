# Homelab Infrastructure

A small infrastructure-as-code homelab built with Terraform, KVM/libvirt, Ansible, Docker, Uptime Kuma, and Prometheus.

## Architecture

Terraform manages the VM through libvirt. Ansible configures the guest over SSH and deploys the monitoring services with Docker Compose. Uptime Kuma checks service availability; Prometheus collects operating system metrics from the VM.

```mermaid
flowchart LR
    Mac[Admin workstation]
    Host[Ubuntu Server host<br/>Terraform, Ansible, KVM/QEMU, libvirt]
    VM[Ubuntu Server VM]
    Docker[Docker Engine + Compose]
    Kuma[Uptime Kuma]
    Prometheus[Prometheus]
    NodeExporter[Node Exporter<br/>VM metrics]

    Mac -->|SSH administration| Host
    Mac -->|SSH tunnel via host to loopback UIs| VM
    Host -->|Terraform / libvirt / NAT| VM
    Host -->|Ansible over SSH| VM
    VM --> Docker
    Docker --> Kuma
    Docker --> Prometheus
    Docker --> NodeExporter
    Kuma -->|TCP availability checks| Host
    Kuma -->|TCP availability checks| VM
    Prometheus -->|Scrapes CPU, memory, disk, network metrics| NodeExporter
```

## Technology

| Layer | Technology | Purpose |
| --- | --- | --- |
| Virtualization host | Ubuntu Server, KVM, QEMU, libvirt | Runs and manages the virtual machine |
| Infrastructure provisioning | Terraform, `dmacvicar/libvirt` provider | Defines the VM and its disk |
| Guest configuration | Ansible | Installs Docker Engine and Docker Compose |
| Container deployment | Docker Compose | Runs the monitoring services |
| Availability monitoring | Uptime Kuma | Checks TCP service availability on the host and guest |
| Metrics monitoring | Prometheus and Node Exporter | Collects and stores metrics from the Ubuntu VM |

## Repository layout

```text
homelab-infrastructure/
├── ansible-homelab/
│   ├── README.md
│   ├── inventory/
│   ├── playbooks/
│   │   ├── docker.yml
│   │   ├── monitoring.yml
│   │   └── files/
│   │       ├── prometheus/
│   │       │   ├── compose.yaml
│   │       │   └── prometheus.yml
│   │       └── uptime-kuma/
│   │           └── compose.yaml
│   └── requirements.yml
└── terraform-homelab/
    └── terraform/
        ├── main.tf
        └── .terraform.lock.hcl
```

## Current deployment

- An Ubuntu Server guest runs as a libvirt domain.
- The VM has a 25 GiB virtual disk using raw format.
- The guest receives a predictable address through a libvirt DHCP reservation.
- Ansible installs Docker Engine and the Compose plugin on the guest.
- Uptime Kuma runs in Docker Compose and stores its data in a named Docker volume.
- Prometheus and Node Exporter run in Docker Compose. Prometheus stores metrics in a named volume.
- Prometheus scrapes the VM’s CPU, memory, filesystem, and network metrics every 30 seconds. Its data retention is capped at seven days or 1 GB.
- Node Exporter collects metrics from the Ubuntu VM. The Lenovo virtualization host is not yet a Prometheus metrics target.
- The Kuma and Prometheus web interfaces listen on the VM’s loopback interface and are accessed through an SSH tunnel.

## Managing the infrastructure

Run Terraform from the repository root:

```bash
cd terraform-homelab/terraform
terraform init
terraform plan
```

Review the plan before applying infrastructure changes.

Run Ansible from the repository root:

```bash
cd ansible-homelab
ansible-galaxy collection install -r requirements.yml
ansible-playbook playbooks/docker.yml --ask-become-pass
ansible-playbook playbooks/monitoring.yml --ask-become-pass
```

The Docker playbook installs Docker Engine and Compose from Docker’s official Ubuntu package repository. The monitoring playbook deploys Uptime Kuma, Prometheus, and Node Exporter using `community.docker.docker_compose_v2`.

## Accessing the monitoring interfaces

From the admin workstation, open an SSH tunnel through the Ubuntu host to the VM:

```bash
ssh -N -J <user>@<host-lan-address> \
  -L 3001:127.0.0.1:3001 \
  -L 9090:127.0.0.1:9090 \
  <user>@<guest-reserved-address>
```

Keep the tunnel open, then visit:

- Uptime Kuma: [http://localhost:3001](http://localhost:3001)
- Prometheus: [http://localhost:9090](http://localhost:9090)

Replace the placeholders with your local SSH account and network addresses.

## Roadmap

- Add Node Exporter metrics for the Lenovo virtualization host.
- Document backup and restore procedures for VM and application data.
- Add automated Terraform and Ansible validation to the repository.
- Consider Grafana dashboards as the monitoring setup grows.
