# Variables for step 1. Values are set in terraform.tfvars (settings),
# connection.auto.tfvars (Cloud Director connection) and vms.auto.tfvars
# (the VM list); all three files are loaded automatically. The password comes
# from the TF_VAR_vcd_password environment variable.

# --- Cloud Director connection ---

variable "vcd_url" {
  description = "Cloud Director API URL, ending in /api"
  type        = string
}

variable "vcd_org" {
  description = "Organization the VMs are created in"
  type        = string
}

variable "vcd_vdc" {
  description = "Virtual data center the VMs are created in"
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

# --- Template ---

variable "catalog_name" {
  description = "Catalog that holds the VM template"
  type        = string
}

variable "template_name" {
  description = "vApp template to build the VMs from"
  type        = string
}

# --- VM list ---

# The checks below stop a plan before anything is created if the list has a mistake
variable "vm_groups" {
  description = "Groups of VMs sharing one size; cpus, memory_gb and disks_gb fall back to the defaults"
  type = map(object({
    cpus      = optional(number)
    memory_gb = optional(number)
    disks_gb  = optional(list(number), [])
    vms       = map(string) # name => IP
  }))

  validation {
    condition     = alltrue(flatten([for g in values(var.vm_groups) : [for name in keys(g.vms) : length(name) <= 15]]))
    error_message = "VM names must be 15 characters or fewer (Windows computer name limit)."
  }

  validation {
    condition     = alltrue(flatten([for g in values(var.vm_groups) : [for ip in values(g.vms) : can(cidrhost("${ip}/32", 0))]]))
    error_message = "Every VM needs a valid IPv4 address."
  }

  validation {
    condition = (
      length(distinct(flatten([for g in values(var.vm_groups) : values(g.vms)]))) ==
      length(flatten([for g in values(var.vm_groups) : values(g.vms)]))
    )
    error_message = "Two VMs have the same IP address."
  }

  validation {
    condition = (
      length(distinct(flatten([for g in values(var.vm_groups) : keys(g.vms)]))) ==
      length(flatten([for g in values(var.vm_groups) : keys(g.vms)]))
    )
    error_message = "The same VM name is listed in more than one group."
  }

  validation {
    condition     = alltrue([for g in values(var.vm_groups) : length(g.disks_gb) <= 3])
    error_message = "disks_gb can list at most 3 sizes: OS disk, data disk 1, data disk 2."
  }
}

# --- VM settings ---

variable "cpus" {
  description = "Default number of vCPUs"
  type        = number
}

variable "memory_gb" {
  description = "Default memory in GB"
  type        = number
}

variable "data_drive_letters" {
  description = "Windows drive letters for data disk 1 and data disk 2"
  type        = list(string)
  default     = ["L", "W"]

  validation {
    condition     = length(var.data_drive_letters) == 2 && alltrue([for l in var.data_drive_letters : can(regex("^[D-Z]$", l))])
    error_message = "Give exactly two drive letters from D to Z, e.g. [\"L\", \"W\"]."
  }
}

# --- Network (used by the customization script) ---

variable "network_name" {
  description = "Org network to connect the VMs to"
  type        = string
}

variable "nic_name" {
  description = "Windows network adapter name used by netsh"
  type        = string
  default     = "Ethernet0"
}

variable "netmask" {
  description = "Subnet mask"
  type        = string
}

variable "gateway" {
  description = "Default gateway"
  type        = string
}

variable "dns_primary" {
  description = "Primary DNS server"
  type        = string
}

variable "dns_secondary" {
  description = "Secondary DNS server"
  type        = string
}
