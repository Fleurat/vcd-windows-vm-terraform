# Windows Server VMs on VMware Cloud Director with Terraform

Deploy batches of Windows Server VMs from a vApp template in VMware Cloud Director
(VCD), in two steps:

1. **Step 1: deploy.** Creates the VMs with their own CPU, RAM, disk sizes and static
   IPs. VCD guest customization gives each VM a new SID and joins it to the org's
   domain. A script inside Windows sets the IP and DNS, brings the data disks online
   with fixed drive letters, grows the partitions, removes the floppy drive and shuts
   the VM down when it's done.
2. **Step 2: finish.** Once the VMs are off: turns guest customization off, clears the
   stored script from VCD and sets the guest OS type to Windows Server 2025.

After each step Terraform forgets the VMs (`terraform state rm`). A later run can only
create new VMs and can never change or delete ones you deployed before.

## Requirements

- Terraform 1.7 or newer (for `import` blocks with `for_each`)
- A VCD account that can create VMs in the org VDC
- A Windows Server vApp template with VMware Tools, and with an OS disk plus two data
  disks on paravirtual SCSI controllers: OS disk on bus 0 unit 0, data disks on bus 1
  units 0 and 1
- Domain join settings configured on the VCD organization (used by `join_org_domain`)

## Layout

```
step1-deploy-vms/
  step1.tf                 provider, template lookup and the VM resource (with the Windows script)
  variables.tf             variable definitions and checks on the VM list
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

The two `*.auto.tfvars` files in step 2 are symbolic links, so the VM list and the
connection are kept in one place. On Windows, clone with `git clone -c core.symlinks=true`
(and Developer Mode on), or copy the two files into step 2.

## Setup

1. Fill in your values (all values in the repo are examples):
   - `step1-deploy-vms/connection.auto.tfvars`: VCD URL, org, VDC and user
   - `step1-deploy-vms/terraform.tfvars`: catalog, template, network, gateway, DNS
   - `step1-deploy-vms/vms.auto.tfvars`: the VMs to create
2. Set the password in your shell. It is never stored in a file:
   ```bash
   export TF_VAR_vcd_password='your-password'
   ```
3. Initialize both folders:
   ```bash
   cd step1-deploy-vms && terraform init && cd ..
   cd step2-guestos-win2025 && terraform init && cd ..
   ```

## The VM list

VMs are grouped. Every VM in a group gets the group's size, so one line changes them
all. `cpus`, `memory_gb` and `disks_gb` are optional; leave them out to use the defaults
from `terraform.tfvars` and the template's disk sizes.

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

A plan stops before creating anything if a name is longer than 15 characters, an IP
is invalid, two VMs share a name or an IP, or a group lists more than 3 disk sizes.

## Run

**Step 1:** create the VMs, one at a time:

```bash
cd step1-deploy-vms
terraform plan
terraform apply -parallelism=1 -auto-approve && terraform state rm 'vcd_vm.step1'
```

Each VM shuts itself down 5 minutes after Windows customization finishes.

**Step 2:** when every VM is powered off:

```bash
cd ../step2-guestos-win2025
terraform plan
terraform apply -auto-approve && terraform state rm 'vcd_vm.step2'
```

If a VM is still on, step 2 stops before changing anything; wait and run it again.
Set `power_on = true` in step 2's `terraform.tfvars` to start the VMs afterwards.

**Next batch:** replace the VMs in `vms.auto.tfvars` with the new ones. VMs you
already deployed must be removed from the list, or step 1 will try to create them again.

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

## Safety

- `prevent_destroy` on both VM resources: any plan that would delete or replace a VM fails.
- `terraform state rm` after each run: Terraform never keeps VMs it could change later.
- Step 2 only changes customization, the stored script, the OS type and power state;
  everything else is listed in `ignore_changes`.
- Step 2 refuses VMs that are still powered on, instead of forcing them off.

## Guest OS type IDs

| `os_type` | Windows Server |
|---|---|
| `windows2022srvNext_64Guest` | 2025 (default) |
| `windows2019srvNext_64Guest` | 2022 |
| `windows2019srv_64Guest` | 2019 |
