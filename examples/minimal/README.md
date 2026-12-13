<!--
  Header for the minimal example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Minimal example

The smallest valid call to this module, and deliberately the least invasive one: a single security
contact. Every input is optional, so any one of them would be a valid minimal call; a contact is
chosen because it is additive, costs nothing, and destroying it leaves the subscription exactly as
it was found.

The pricing plans are not exercised here on purpose. Moving a resource type to Standard bills from
the moment it applies, and removing an entry later resets that type to Free, which turns the plan
off. Neither belongs in an example that runs unattended.

Run it with `just e2e minimal`, which applies the stack then always destroys it.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
# Minimal call: a single security contact.
#
# Every input to this module is optional, so the smallest valid call is any one of them. A contact
# is the one chosen here deliberately: it is subscription scoped but purely additive, it costs
# nothing, and destroying it leaves the subscription exactly as it was found.
#
# The pricing plans are NOT exercised here on purpose. Moving a resource type to Standard bills
# from the moment it applies, and removing an entry later resets that type to Free, which turns the
# plan off. Neither belongs in an example that runs unattended in CI.
module "this" {
  source = "../../"

  security_contacts = {
    soc = {
      email = "soc@example.com"
    }
  }
}
```

## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_azurerm"></a> [azurerm](#requirement\_azurerm) | >= 5.0.0, < 6.0.0 |

## Providers

No providers.

## Modules

| Name | Source | Version |
|------|--------|---------|
| <a name="module_this"></a> [this](#module\_this) | ../../ | n/a |

## Resources

No resources.

## Inputs

No inputs.

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_security_contact_ids"></a> [security\_contact\_ids](#output\_security\_contact\_ids) | Map of contact name to its id. |
| <a name="output_standard_tier_resource_types"></a> [standard\_tier\_resource\_types](#output\_standard\_tier\_resource\_types) | The resource types on the billable Standard tier. Empty here, which is the point of the minimal example. |
<!-- END_TF_DOCS -->
