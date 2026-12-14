# Step 1: deploy Windows Server VMs from a vApp template in VMware Cloud Director.
#
# What it does for every VM listed in vms.auto.tfvars:
#   - creates a standalone VM from the template with the group's CPU, RAM and disk sizes
#   - connects it to the org network with a fixed IP
#   - runs guest OS customization (new SID, join the org's domain) and the script below,
#     which sets the IP/DNS, brings the data disks online with fixed drive letters,
#     grows partitions, removes the floppy drive and shuts Windows down 5 minutes later
#
# How to run (from this folder):
#   terraform apply -parallelism=1 -auto-approve && terraform state rm 'vcd_vm.step1'
#     -parallelism=1   creates the VMs one at a time
#     state rm         makes Terraform forget the VMs afterwards, so a later run
#                      only creates new ones and can never change or delete these
#
# Next: wait until every VM is powered off, then run ../step2-guestos-win2025.
#
# Files in this folder:
#   step1.tf                  this file: provider, template lookup and the VM resource
#   variables.tf              variable definitions and checks on the VM list
#   terraform.tfvars          catalog, template, network and default sizes
#   connection.auto.tfvars    Cloud Director URL, org, VDC and user, shared with step 2
#   vms.auto.tfvars           the VM list (names, IPs, sizes), shared with step 2
#   outputs.tf                name, IP and ID of each VM created

terraform {
  required_providers {
    vcd = {
      source  = "vmware/vcd"
      version = "~> 3.13"
    }
  }
}

# Connection to Cloud Director; org and vdc are where the VMs are created.
# The password comes from the TF_VAR_vcd_password environment variable.
provider "vcd" {
  url                  = var.vcd_url
  org                  = var.vcd_org
  vdc                  = var.vcd_vdc
  user                 = var.vcd_user
  password             = var.vcd_password
  allow_unverified_ssl = var.vcd_allow_unverified_ssl
}

# Look up the template the VMs are built from (read only)
data "vcd_catalog" "catalog" {
  name = var.catalog_name
}

data "vcd_catalog_vapp_template" "windows" {
  catalog_id = data.vcd_catalog.catalog.id
  name       = var.template_name
}

locals {
  # Flatten the groups into one VM list: name => { ip, cpus, memory_gb, disks_gb }
  vms = merge([
    for g in values(var.vm_groups) : {
      for name, ip in g.vms : name => {
        ip        = ip
        cpus      = g.cpus
        memory_gb = g.memory_gb
        disks_gb  = g.disks_gb
      }
    }
  ]...)

  # The template's disks, in the order disks_gb lists their sizes
  template_disks = [
    { bus_number = 0, unit_number = 0 }, # OS disk
    { bus_number = 1, unit_number = 0 }, # data disk 1
    { bus_number = 1, unit_number = 1 }, # data disk 2
  ]
}

# One VM per entry in local.vms: each.key = name, each.value = its settings
resource "vcd_vm" "step1" {
  for_each = local.vms

  # VM name in VCD and Windows computer name are the same
  name             = each.key
  computer_name    = each.key
  vapp_template_id = data.vcd_catalog_vapp_template.windows.id

  # Size: the group's value, or the default from terraform.tfvars when the group has none
  cpus                   = coalesce(each.value.cpus, var.cpus)
  memory                 = coalesce(each.value.memory_gb, var.memory_gb) * 1024 # VCD wants MB
  cpu_hot_add_enabled    = true                                                 # CPU and RAM can be raised later without a power-off
  memory_hot_add_enabled = true

  # Resize the template's disks when disks_gb gives a size for them
  dynamic "override_template_disk" {
    for_each = { for i, size in each.value.disks_gb : i => size }

    content {
      bus_type    = "paravirtual"
      size_in_mb  = override_template_disk.value * 1024
      bus_number  = local.template_disks[override_template_disk.key].bus_number
      unit_number = local.template_disks[override_template_disk.key].unit_number
    }
  }

  # One NIC on the org network with the IP from the VM list
  network {
    name               = var.network_name
    type               = "org"
    ip_allocation_mode = "MANUAL"
    ip                 = each.value.ip
  }

  # Guest OS customization, run by VCD on the VM's first boot
  customization {
    enabled                    = true
    force                      = false # don't re-run customization on an existing VM
    change_sid                 = true  # new Windows SID (sysprep), needed for domain join
    allow_local_admin_password = false # keep the template's local admin password
    auto_generate_password     = false
    join_domain                = true
    join_org_domain            = true # use the domain settings configured on the org

    # Batch script VCD runs inside Windows. ${...} values are filled in by Terraform;
    # %1 is set by VCD to "precustomization" or "postcustomization".
    initscript = <<-EOT
@echo off

REM VCD calls this script twice; only run after customization
if not "%1"=="postcustomization" exit /b 0

netsh interface ipv4 set address name="${var.nic_name}" static ${each.value.ip} ${var.netmask} ${var.gateway}

netsh interface ipv4 set dnsservers name="${var.nic_name}" static ${var.dns_primary} primary

netsh interface ipv4 add dnsservers name="${var.nic_name}" ${var.dns_secondary} index=2

REM Bring all non-OS disks online and writable
powershell.exe -ExecutionPolicy Bypass -Command "Get-Disk | Where-Object {$_.Number -ne 0} | ForEach-Object { Set-Disk -Number $_.Number -IsOffline $false; Set-Disk -Number $_.Number -IsReadOnly $false }"

REM Set drive letters: data disk 1 (Disk 1) = ${var.data_drive_letters[0]}:, data disk 2 (Disk 2) = ${var.data_drive_letters[1]}:
powershell.exe -ExecutionPolicy Bypass -Command "Get-Partition -DiskNumber 1 | Where-Object { $_.DriveLetter -match '[A-Z]' } | Set-Partition -NewDriveLetter ${var.data_drive_letters[0]}; Get-Partition -DiskNumber 2 | Where-Object { $_.DriveLetter -match '[A-Z]' } | Set-Partition -NewDriveLetter ${var.data_drive_letters[1]}"

REM Grow every drive letter's partition to fill its disk (uses any extra space from disks_gb)
powershell.exe -ExecutionPolicy Bypass -Command "Update-HostStorageCache; Get-Partition | Where-Object { $_.DriveLetter -match '[A-Z]' } | ForEach-Object { $max = (Get-PartitionSupportedSize -DriveLetter $_.DriveLetter).SizeMax; if ($max -gt $_.Size + 1MB) { Resize-Partition -DriveLetter $_.DriveLetter -Size $max } }"

REM Remove floppy drive A: from Windows
powershell.exe -ExecutionPolicy Bypass -Command "Get-PnpDevice -Class FloppyDisk,FDC -ErrorAction SilentlyContinue | Disable-PnpDevice -Confirm:$false"
sc config flpydisk start= disabled

REM Shut down Windows 5 minutes after customization finishes
shutdown /s /t 300 /c "Customization finished - shutting down"

exit /b 0
EOT

  }

  # Refuse any plan that would destroy or replace a VM; remove to delete on purpose
  lifecycle {
    prevent_destroy = true
  }
}
