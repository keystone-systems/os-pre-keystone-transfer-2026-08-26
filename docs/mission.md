# Mission

## Purpose

Keystone OS serves homelab enthusiasts who want a declarative operating system that provides a secure configuration-as-code foundation. Its first outcome is a fast way to test three Keystone OS virtual machines—server, workstation, and laptop/thin client—with full-disk encryption, Secure Boot, and TPM unlock, forming a small networked fleet. Server and workstation installs use ZFS; laptop installs do not, to preserve hibernation support.

## Mission success

- Three VM install types—server, workstation, and laptop/thin client—can be created and installed with Keystone OS.
- The installed VMs use full-disk encryption, Secure Boot, and TPM unlock.
- Headscale/Tailscale reports that all three VMs can see and communicate with one another on the same network as a fleet.
- The first success measure is owned by the Keystone development team.
- Existing OS-specific implementation in the deprecated `~/repos/ncrmro/keystone` repository is noted for future migration planning only; it is not imported during setup.


<!--
## KPIs

No KPI table is seeded during project setup.
Run DeepWork `project_kpi/create` from the project-lead profile to create
`docs/kpis/KPI-N.md` and update this section with evidence-backed KPI references.
Erase this comment when KPI references are added.
-->
