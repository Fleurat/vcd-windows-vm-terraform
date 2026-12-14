# The one VM list, used by both steps:
#   step 1 creates these VMs, step 2 reads the same names (via a link).
#
# VMs are in groups. Every VM in a group gets the group's size, so changing
# one line changes them all. Group settings are optional:
#   cpus      = number of vCPUs              (default: cpus in terraform.tfvars)
#   memory_gb = RAM in GB                    (default: memory_gb in terraform.tfvars)
#   disks_gb  = [OS, data 1, data 2] in GB   (default: the template's sizes)
#               list only as many as you want to change; sizes can only grow
# Inside vms: one line per VM, "NAME" = "IP" (name max 15 characters).
#
# After a successful run, remove the VMs you created from this list (or replace
# them with the next batch): Terraform forgets them after each run, so leaving
# them here would try to create them again.
vm_groups = {
  "WEB" = {
    cpus      = 4
    memory_gb = 8
    disks_gb  = [100, 20, 20] # OS, data 1, data 2
    vms = {
      "APP-WEB-01" = "192.168.10.21"
      "APP-WEB-02" = "192.168.10.22"
      "APP-WEB-03" = "192.168.10.23"
    }
  }

  "DB" = {
    cpus      = 8
    memory_gb = 32
    disks_gb  = [100, 200, 100] # bigger data disks
    vms = {
      "APP-DB-01" = "192.168.10.31"
      "APP-DB-02" = "192.168.10.32"
    }
  }

  # A group can leave out settings to use the defaults and the template's disk sizes:
  # "UTIL" = {
  #   vms = {
  #     "APP-UTIL-01" = "192.168.10.41"
  #   }
  # }
}
