# Cloud Director connection, used by both steps (step 2 has a link to this file).
# Replace the example values with your own.
#
# The password is NOT stored here. Set it in your shell before running Terraform:
#   export TF_VAR_vcd_password='your-password'

vcd_url                  = "https://vcd.example.com/api"
vcd_org                  = "my-org"
vcd_vdc                  = "my-vdc"
vcd_user                 = "terraform-user"
vcd_allow_unverified_ssl = false # true if the API uses a self-signed certificate
