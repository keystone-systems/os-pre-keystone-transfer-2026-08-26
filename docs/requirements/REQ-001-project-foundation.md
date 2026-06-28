# REQ-001: Project foundation

## Overview

Keystone OS exists to give homelab enthusiasts a declarative, secure configuration-as-code operating system foundation. This first requirement defines the observable foundation outcome: a small VM fleet that can be installed, unlocked securely, and verified as network-connected.

## Requirements

### REQ-001.1: Iteration Friendly Development Three-node secure VM fleet

1. Keystone OS MUST provide a verification path, using a VM test harness, that creates and installs three VM roles—server, workstation, and laptop/thin client—with full-disk encryption, Secure Boot, and TPM unlock, and verifies through Headscale/Tailscale that all three VMs can see and communicate with one another on the same network.

## Verification

- Primary path: VM test harness.
- Mission KPI: none — KPI work is intentionally deferred to `project_kpi/create`.
- External links: none — no external evidence links have been established yet.
