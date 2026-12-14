# Settings for step 2. The VMs to update come from step 1's list
# (vms.auto.tfvars is a link to ../step1-deploy-vms/vms.auto.tfvars).
# They must exist and be powered off.

# true = start the VMs after the change, false = leave them off
power_on = false
