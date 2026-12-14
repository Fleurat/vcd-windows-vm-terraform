# Windows Server VMs on VMware Cloud Director with Terraform

![Terraform](https://img.shields.io/badge/Terraform-%E2%89%A51.7-7B42BC?logo=terraform&logoColor=white)
![VMware Cloud Director](https://img.shields.io/badge/VMware%20Cloud%20Director-vmware%2Fvcd-607078?logo=vmware&logoColor=white)
![Windows Server](https://img.shields.io/badge/Windows%20Server-2022%20%7C%202025-0078D4?logo=windows&logoColor=white)
![License: MIT](https://img.shields.io/badge/License-MIT-green)

Deploy batches of Windows Server VMs on VMware Cloud Director (VCD) from one short VM
list: each VM gets its own size, static IP, domain join and data drive letters, then is
finalized automatically. Built as a safe, repeatable two-step workflow that can never
touch VMs from earlier batches.

> Companion project for Proxmox VE:
> [proxmox-windows-vm-terraform](https://github.com/Fleurat/proxmox-windows-vm-terraform)

## Highlights

- **One VM list for everything.** VMs are grouped by size; changing one line resizes a
  whole group. The same file feeds both steps.
- **Validated before anything is created.** Plans stop on names longer than 15
  characters, invalid IPs, duplicate names or IPs, and too many disk sizes.
- **Hands-off Windows setup.** VCD guest customization (new SID, domain join) plus a
  script inside Windows: static IP and DNS, data disks online with fixed drive letters,
  partitions grown to fill resized disks, floppy drive removed, automatic shutdown.
- **Clean finish.** Step 2 turns customization off, clears the stored script from VCD
  and corrects the guest OS type to Windows Server 2025.
- **Safe by design.** `prevent_destroy`, a powered-off check, `ignore_changes` on
  everything step 2 doesn't own, and `terraform state rm` after each run.
- **No secrets in the repo.** The password comes from an environment variable.

## How it works

```mermaid
flowchart LR
    A[vms.auto.tfvars<br/>VM groups, names, IPs] --> B
    subgraph B[Step 1: deploy]
        B1[VM from vApp template] --> B2[CPU, RAM, disk sizes]
        B2 --> B3[Guest customization:<br/>new SID, domain join]
    end
    B --> C[Script inside Windows:<br/>IP, DNS, disks, drive letters]
    C --> D[VMs shut down<br/>after 5 minutes]
    D --> E
    subgraph E[Step 2: finish]
        E1[Import VMs] --> E2[Customization off,<br/>script cleared]
        E2 --> E3[OS type: Server 2025]
    end
    A --> E
```

After each step, `terraform state rm` makes Terraform forget the VMs. A later run can
only create new VMs; it can never change or delete ones deployed before.

## Requirements

- Terraform 1.7 or newer (for `import` blocks with `for_each`)
- A VCD account that can create VMs in the org VDC
- A Windows Server vApp template with VMware Tools, and with an OS disk plus two data
  disks on paravirtual SCSI controllers: OS disk on bus 0 unit 0, data disks on bus 1
  units 0 and 1
- Domain join settings configured on the VCD organization (used by `join_org_domain`)

## Project structure

```
step1-deploy-vms/
  step1.tf                 provider, template lookup and the VM resource (with the Windows script)
  variables.tf             variables and validation rules for the VM list
  terraform.tfvars         catalog, template, network, default sizes, drive letters
  connection.auto.tfvars   VCD URL, org, VDC and user (shared with step 2)
  vms.auto.tfvars          the VM list (shared with step 2)
  outputs.tf               name, IP and ID of each VM created
step2-guestos-win2025/
  step2.tf                 imports the VMs and changes customization, script and OS type
  variables.tf
  terraform.tfvars         power_on setting
  connection.auto.tfvars   link to step 1's file
  vms.auto.tfvars          link to step 1's file
```

The two `*.auto.tfvars` links in step 2 keep the VM list and connection in one place.
On Windows, clone with `git clone -c core.symlinks=true` (with Developer Mode on), or
copy the two files into step 2.

## Quick start

1. Fill in your values (everything in the repo is an example):
   - `step1-deploy-vms/connection.auto.tfvars`: VCD URL, org, VDC and user
   - `step1-deploy-vms/terraform.tfvars`: catalog, template, network, gateway, DNS
   - `step1-deploy-vms/vms.auto.tfvars`: the VMs to create
2. Set the password in your shell (it is never stored in a file):
   ```bash
   export TF_VAR_vcd_password='...'
   ```
3. Deploy (one VM at a time):
   ```bash
   cd step1-deploy-vms
   terraform init
   terraform plan
   terraform apply -parallelism=1 -auto-approve && terraform state rm 'vcd_vm.step1'
   ```
   Each VM shuts itself down 5 minutes after Windows customization finishes.
4. When every VM is powered off, finish:
   ```bash
   cd ../step2-guestos-win2025
   terraform init
   terraform apply -auto-approve && terraform state rm 'vcd_vm.step2'
   ```
   If a VM is still on, step 2 stops before changing anything; wait and run it again.
   Set `power_on = true` in step 2's `terraform.tfvars` to start the VMs afterwards.

For the next batch, replace the VMs in `vms.auto.tfvars` with new ones. VMs already
deployed must be removed from the list, or step 1 will try to create them again.

## The VM list

```hcl
vm_groups = {
  "WEB" = {
    cpus      = 4
    memory_gb = 8
    disks_gb  = [100, 20, 20] # OS, data 1, data 2 (sizes can only grow)
    vms = {
      "APP-WEB-01" = "192.168.10.21"
      "APP-WEB-02" = "192.168.10.22"
    }
  }
}
```

`cpus`, `memory_gb` and `disks_gb` are optional; leave them out to use the defaults from
`terraform.tfvars` and the template's disk sizes.

## What the Windows script does

The script in `step1.tf` runs once inside each VM, after VCD customization
(`postcustomization`):

| Step | Command |
|---|---|
| Static IP and DNS | `netsh` on the adapter named in `nic_name` |
| Data disks online and writable | `Set-Disk` |
| Drive letters for data disk 1 and 2 | `Set-Partition` (`data_drive_letters`, default L: and W:) |
| Grow partitions to fill their disks | `Resize-Partition` |
| Remove the floppy drive | `Disable-PnpDevice`, `sc config flpydisk` |
| Shut down after 5 minutes | `shutdown /s /t 300` |

## Design decisions

| Decision | Why |
|---|---|
| Two steps instead of one | Changing the guest OS type needs the VM off, and customization must stay on until Windows setup has finished. |
| `terraform state rm` after each run | Deployed servers are long-lived. Forgetting them means no later plan can ever modify or destroy them. |
| Step 2 uses `import` blocks | Existing VMs are adopted without hand-written import commands, and only for the duration of one run. |
| `ignore_changes` on most attributes | Step 2 owns only customization, the stored script, OS type and power state; everything else stays exactly as deployed. |
| Precondition: VM must be off | Step 2 refuses running VMs instead of letting the provider force a hard power-off. |
| Script cleared with a single space | The provider treats an empty value as "not set" and would keep the old script. |
| `-parallelism=1` | VMs are created one at a time, which keeps load on the template and storage predictable. |

## Guest OS type IDs

| `os_type` | Windows Server |
|---|---|
| `windows2022srvNext_64Guest` | 2025 (default) |
| `windows2019srvNext_64Guest` | 2022 |
| `windows2019srv_64Guest` | 2019 |

## License

[MIT](LICENSE)
