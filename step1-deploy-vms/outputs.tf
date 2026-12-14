# Printed at the end of terraform apply. Empty after 'terraform state rm',
# because Terraform no longer tracks the VMs then.
output "vms" {
  description = "Each VM's name, IP and VCD ID"
  value = {
    for name, vm in vcd_vm.step1 : name => {
      ip = vm.network[0].ip
      id = vm.id
    }
  }
}
