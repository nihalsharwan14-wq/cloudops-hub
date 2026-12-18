# CloudOps Hub — Automated Azure Infrastructure & Load-Balanced Web Stack

A hands-on, portfolio-ready **Microsoft Azure** infrastructure project automated with **Azure CLI (Bash)** and **Terraform**. It provisions a segmented Virtual Network, deploys two private Ubuntu web servers behind a **Standard Load Balancer** (no public IPs on VMs), configures Nginx remotely via **Azure Run Command**, and stages companion modules for **Storage, Monitoring, Key Vault, and Serverless Functions**.

---

## Architecture Overview

```text
                        [ Internet Users ]
                                |
                          HTTP (Port 80)
                                v
                 [ Standard Public IP (Static) ]
                                |
                 [ Azure Standard Load Balancer ]
                   ├── TCP Health Probe (Port 80)
                   └── LB Rule (fe-web → be-web-pool)
                                |
        +-----------------------+-----------------------+
        |                                               |
   [ snet-web (10.0.1.0/24) + nsg-web (Allow 80) ]      |
        |                                               |
  [ vm-web-01 ]                                   [ vm-web-02 ]
  Ubuntu 22.04 | Nginx                            Ubuntu 22.04 | Nginx
  (No Public IP)                                  (No Public IP)

  Additional Isolated Subnets in vnet-cloudops-prod (10.0.0.0/16):
  ├── snet-data (10.0.2.0/24)         — Reserved for data/database tier
  └── AzureBastionSubnet (10.0.3.0/26) — Reserved for secure Bastion access

