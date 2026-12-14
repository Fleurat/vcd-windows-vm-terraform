# Step 2: finish the VMs created by ../step1-deploy-vms.
#
# What it does for every VM in the shared list (vms.auto.tfvars):
#   - turns guest OS customization off, so VCD never re-runs sysprep on it
#   - replaces the stored step 1 script with a single space, so it no longer
#     shows in the VCD web UI
#   - sets the guest OS type (default: Windows Server 2025)
# Nothing else on the VMs is changed (see ignore_changes below).
#
# Run it only after every VM has finished Windows setup and is powered off;
# a VM that is still on stops the run before anything is changed.
#
# How to run (from this folder):
#   terraform apply -auto-approve && terraform state rm 'vcd_vm.step2'
#     the import block adopts the existing VMs; state rm forgets them afterwards
#
# Files in this folder:
#   step2.tf                  this file
#   variables.tf              variable definitions
#   terraform.tfvars          power_on setting
#   connection.auto.tfvars    link to ../step1-deploy-vms/connection.auto.tfvars
#   vms.auto.tfvars           link to ../step1-deploy-vms/vms.auto.tfvars (same VM list)

terraform {
  required_providers {
    vcd = {
      source  = "vmware/vcd"
      version = "~> 3.13"
    }
  }
}

# Connection to Cloud Director (same as step 1).
# The password comes from the TF_VAR_vcd_password environment variable.
provider "vcd" {
  url                  = var.vcd_url
  org                  = var.vcd_org
  vdc                  = var.vcd_vdc
  user                 = var.vcd_user
  password             = var.vcd_password
  allow_unverified_ssl = var.vcd_allow_unverified_ssl
}

locals {
  # Every VM name from step 1's groups
  vm_names = toset(flatten([for g in values(var.vm_groups) : keys(g.vms)]))
}

# Current state of each VM, used to check it is powered off
data "vcd_vm" "current" {
  for_each = local.vm_names

  org  = var.vcd_org
  vdc  = var.vcd_vdc
  name = each.key
}

# Bring the existing VMs into this folder's state (import ID: org.vdc.vm-name)
import {
  for_each = local.vm_names

  to = vcd_vm.step2[each.key]
  id = "${var.vcd_org}.${var.vcd_vdc}.${each.key}"
}

# One entry per existing VM; only the settings below are changed
resource "vcd_vm" "step2" {
  for_each = local.vm_names

  org      = var.vcd_org
  vdc      = var.vcd_vdc
  name     = each.key
  os_type  = var.os_type  # guest OS type shown in VCD
  power_on = var.power_on # leave off, or start the VM after the change

  # Turn customization off and blank the stored step 1 script in the VCD UI
  # (a single space: the provider ignores an empty value and keeps the old script)
  customization {
    enabled    = false
    initscript = " "
  }

  lifecycle {
    # Refuse any plan that would delete or replace a VM
    prevent_destroy = true

    # Changing the OS type needs the VM off; refuse instead of a hard power-off
    precondition {
      condition     = data.vcd_vm.current[each.key].status_text == "POWERED_OFF"
      error_message = "${each.key} is still powered on. Wait for it to shut down after customization, then run again."
    }

    # Only os_type, power_on, customization.enabled and the script are managed here;
    # leave every other setting exactly as the VM has it
    ignore_changes = [
      vapp_template_id, catalog_name, template_name, computer_name,
      cpu_hot_add_enabled, memory_hot_add_enabled, network, boot_options,
      customization[0].change_sid,
      customization[0].join_domain, customization[0].join_org_domain,
      customization[0].force, customization[0].allow_local_admin_password,
      customization[0].auto_generate_password, customization[0].number_of_auto_logons,
      customization[0].must_change_password_on_first_login,
      customization[0].admin_password, customization[0].join_domain_password,
    ]
  }
}
