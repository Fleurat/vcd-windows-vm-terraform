# Settings for step 1. Replace the example values with your own.
# The connection is in connection.auto.tfvars, the VM list in vms.auto.tfvars.

# Template the VMs are built from
catalog_name  = "My Catalog"
template_name = "win2025-template"

# Defaults for any VM group that doesn't set its own
cpus      = 4
memory_gb = 8

# Drive letters for data disk 1 and data disk 2
data_drive_letters = ["L", "W"]

# Network and the static IP settings the script applies inside Windows
network_name  = "App-Network"
nic_name      = "Ethernet0"
netmask       = "255.255.255.0"
gateway       = "192.168.10.1"
dns_primary   = "192.168.10.10"
dns_secondary = "192.168.10.11"
