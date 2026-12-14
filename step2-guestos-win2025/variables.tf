# Variables for step 2. The connection comes from connection.auto.tfvars and
# vm_groups from vms.auto.tfvars (both shared with step 1); power_on from
# terraform.tfvars; os_type uses its default unless set. The password comes
# from the TF_VAR_vcd_password environment variable.

# --- Cloud Director connection (shared with step 1) ---

variable "vcd_url" {
  description = "Cloud Director API URL, ending in /api"
  type        = string
}

variable "vcd_org" {
  description = "Organization the VMs are in"
  type        = string
}

variable "vcd_vdc" {
  description = "Virtual data center the VMs are in"
  type        = string
}

variable "vcd_user" {
  description = "Cloud Director user name"
  type        = string
}

variable "vcd_password" {
  description = "Cloud Director password; set it with: export TF_VAR_vcd_password='...'"
  type        = string
  sensitive   = true
}

variable "vcd_allow_unverified_ssl" {
  description = "Accept a self-signed certificate on the Cloud Director API"
  type        = bool
  default     = false
}

# --- VM list (shared with step 1) ---

variable "vm_groups" {
  description = "VM groups from step 1; only the VM names are used here"
  type        = any
}

# --- Step 2 settings ---

variable "os_type" {
  description = "vSphere guest OS ID (windows2022srvNext_64Guest = Windows Server 2025)"
  type        = string
  default     = "windows2022srvNext_64Guest"
}

variable "power_on" {
  description = "Power the VMs on after the change (false = leave them off)"
  type        = bool
  default     = false
}
