# Homelab Infrastructure

A small infrastructure-as-code homelab built with Terraform, KVM/libvirt, Ansible, Docker, Uptime Kuma, and Prometheus.

## Architecture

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

Terraform manages the VM and its storage. Ansible configures the guest and deploys Docker workloads. Uptime Kuma checks SSH availability on the host and guest.

## Technology

| Layer | Technology | Purpose |
| --- | --- | --- |
| Virtualization host | Ubuntu Server, KVM, QEMU, libvirt | Runs and manages the virtual machine |
| Infrastructure provisioning | Terraform, `dmacvicar/libvirt` provider | Defines the VM and disk |
| Guest configuration | Ansible | Installs Docker Engine and Docker Compose |
| Application deployment | Docker Compose | Runs Uptime Kuma with persistent data |
| Availability monitoring | Uptime Kuma | Checks host and guest TCP services |

## Repository layout

```text
homelab-infrastructure/
├── ansible-homelab/
│   ├── inventory/
│   ├── playbooks/
│   │   ├── docker.yml
│   │   ├── monitoring.yml
│   │   └── files/uptime-kuma/compose.yaml
│   └── requirements.yml
└── terraform-homelab/
    └── terraform/
        ├── main.tf
        └── .terraform.lock.hcl
```

## Current deployment

- One Ubuntu Server guest, managed as a libvirt domain.
- A 25 GiB virtual disk stored in the default libvirt pool.
- The disk uses raw format; Terraform configuration matches the existing volume.
- The guest receives its address from libvirt DHCP, with a reservation for a predictable address.
- Docker Engine and the Compose plugin are installed on the guest by Ansible.
- Uptime Kuma runs as a Compose service and stores its application data in a named Docker volume.
- Kuma’s web port is bound to the guest’s reserved libvirt address. Access it through an SSH tunnel; no router port forwarding is configured.

## Managing the infrastructure

Run Terraform from `terraform-homelab/terraform`:

```bash
terraform init
terraform plan
```

Review the plan before applying infrastructure changes.

Run Ansible from `ansible-homelab`:

```bash
ansible-galaxy collection install -r requirements.yml
ansible-playbook playbooks/docker.yml --ask-become-pass
ansible-playbook playbooks/monitoring.yml --ask-become-pass
```

The Docker playbook installs Docker Engine and Compose from Docker’s official Ubuntu package repository. The monitoring playbook deploys Uptime Kuma using `community.docker.docker_compose_v2`.

## Accessing Uptime Kuma

From the admin workstation, open an SSH tunnel through the Ubuntu host:

```bash
ssh -N -L 3001:<guest-reserved-ip>:3001 <user>@<host-lan-address>
```

Keep the tunnel open, then visit [http://localhost:3001](http://localhost:3001).

## Prometheus metrics

Ansible deploys Prometheus and Node Exporter alongside Uptime Kuma. Prometheus scrapes itself and Node Exporter on the Ubuntu VM every 30 seconds. Metrics are retained for up to seven days, with a 1 GB storage cap.

Node Exporter reports the VM’s CPU, memory, filesystem, and network metrics. It reads the VM filesystem read-only. The Lenovo virtualization host is not yet instrumented.

Access the Prometheus UI through an SSH tunnel:

```bash
ssh -N -L 9090:<guest-reserved-ip>:9090 <user>@<host-lan-address>
## Roadmap

- Document backup and restore procedures for VM and application data.
- Add automated Terraform and Ansible validation to the repository.
