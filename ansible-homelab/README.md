## Prometheus metrics

Ansible deploys Prometheus and Node Exporter alongside Uptime Kuma. Prometheus scrapes itself and Node Exporter on the Ubuntu VM every 30 seconds. Metrics are retained for up to seven days, with a 1 GB storage cap.

Node Exporter reports the VM’s CPU, memory, filesystem, and network metrics. It reads the VM filesystem read-only. The Lenovo virtualization host is not yet instrumented.

Access the Prometheus UI through an SSH tunnel:

```bash
ssh -N -L 9090:<guest-reserved-ip>:9090 <user>@<host-lan-address>
