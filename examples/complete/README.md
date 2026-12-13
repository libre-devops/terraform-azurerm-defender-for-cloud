<!--
  Header for the complete example README. Edit this file, then run `just docs`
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

# Complete example

Every supported input exercised, with the supporting workspace and storage account the module needs
to point at, so the whole thing applies and destroys in one run with nothing left behind.

**Cost:** every `subscription_pricing` entry is pinned to the `Free` tier. Standard bills from the
moment it applies and covers every resource of that type in the subscription, so an example that
runs unattended must not enable it. Change `tier` to `Standard` only for a test you are watching,
and destroy it straight afterwards.

**Blast radius:** destroying this example resets each named resource type to `Free`, which turns
that plan off, and disables each named setting. Run it in a subscription where that is acceptable.

Run it with `just e2e complete`, which applies the stack then always destroys it.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
locals {
  location = lookup(var.regions, var.loc, "uksouth")
  name     = "${var.short}-${var.loc}-${terraform.workspace}-mdc"
}

data "azurerm_client_config" "current" {}

# Supporting resources, so the example applies and destroys in one run with nothing left behind.
resource "azurerm_resource_group" "this" {
  name     = "rg-${local.name}"
  location = local.location

  tags = { environment = terraform.workspace }
}

resource "azurerm_log_analytics_workspace" "this" {
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  tags                = azurerm_resource_group.this.tags

  name              = "law-${local.name}"
  sku               = "PerGB2018"
  retention_in_days = 30
}

resource "azurerm_storage_account" "this" {
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  tags                = azurerm_resource_group.this.tags

  name                            = replace("sa${local.name}01", "-", "")
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  https_traffic_only_enabled      = true
  allow_nested_items_to_be_public = false
  shared_access_key_enabled       = false

  # Nothing reads or writes this account; it exists so the example has a real resource to point an
  # assessment and a storage_defender entry at. Denying by default keeps the example itself a
  # reasonable thing to copy.
  network_rules {
    default_action = "Deny"
    bypass         = ["AzureServices"]
  }
}

# The full surface.
#
# COST: every subscription_pricing entry below is deliberately on the Free tier. Standard bills the
# moment it applies and covers every resource of that type in the subscription, so an example that
# runs unattended must not enable it. Change tier to Standard only for a test you are watching, and
# destroy it straight afterwards.
#
# Note also that removing an entry from subscription_pricing is not a no-op: destroying this
# example resets each named resource type to Free, which turns that plan OFF. Run it in a
# subscription where that is acceptable.
module "this" {
  source = "../../"

  subscription_pricing = {
    Arm = { tier = "Free" }

    CloudPosture = {
      tier = "Free"

      # Extensions are how a plan's capabilities are turned on. They are declared here to show the
      # shape; on the Free tier none of them apply.
      extensions = {
        AgentlessVmScanning = {
          additional_properties = { ExclusionTags = "[]" }
        }
        SensitiveDataDiscovery = {}
      }
    }
  }

  settings = {
    Sentinel = true
    MCAS     = false
  }

  workspace = {
    scope        = "/subscriptions/${data.azurerm_client_config.current.subscription_id}"
    workspace_id = azurerm_log_analytics_workspace.this.id
  }

  server_vulnerability_assessment_provider = "MdeTvm"

  security_contacts = {
    soc = {
      email = "soc@example.com"
      phone = "+441234567890"

      alert_notifications = true
      alerts_to_admins    = false
    }
  }

  # Exports High severity alerts to the workspace. A Workspace action is what makes the automation
  # visible under Continuous Export in the portal; a Logic App action alone would not be.
  automations = {
    "export-high-alerts" = {
      resource_group_name = azurerm_resource_group.this.name
      location            = azurerm_resource_group.this.location
      tags                = azurerm_resource_group.this.tags

      description = "Exports High severity Defender for Cloud alerts to the SOC workspace, so an alert survives beyond the portal's own retention."
      scopes      = ["/subscriptions/${data.azurerm_client_config.current.subscription_id}"]

      actions = [
        {
          resource_id = azurerm_log_analytics_workspace.this.id
          type        = "Workspace"
        },
      ]

      sources = [
        {
          event_source = "Alerts"

          rule_sets = [
            {
              rules = [
                {
                  property_path  = "properties.metadata.severity"
                  property_type  = "String"
                  operator       = "Equals"
                  expected_value = "High"
                },
              ]
            },
          ]
        },
      ]
    }
  }

  # A custom control, and one result recorded against it. The definition on its own reports nothing.
  assessment_policies = {
    shared-key-access = {
      display_name = "Storage accounts should have shared key access disabled"
      description  = "Shared key access allows a caller holding an account key to bypass Entra ID entirely, so no access is attributable to a principal."

      severity              = "High"
      categories            = ["Data"]
      threats               = ["AccountBreach", "DataExfiltration"]
      implementation_effort = "Low"
      user_impact           = "Moderate"

      remediation_description = "Set shared_access_key_enabled to false on the storage account and move callers to Entra ID authentication."
    }
  }

  assessments = {
    shared-key-access-example = {
      target_resource_id = azurerm_storage_account.this.id
      policy_key         = "shared-key-access"

      status = {
        code        = "Healthy"
        description = "Shared key access is disabled on this account."
      }
    }
  }

  # Opting one account out of the subscription default. override_subscription_settings_enabled is
  # what makes this entry take effect at all; without it the subscription plan still decides.
  storage_defender = {
    example = {
      storage_account_id = azurerm_storage_account.this.id

      override_subscription_settings_enabled = true
      malware_scanning_on_upload_enabled     = false
      sensitive_data_discovery_enabled       = false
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

| Name | Version |
|------|---------|
| <a name="provider_azurerm"></a> [azurerm](#provider\_azurerm) | >= 5.0.0, < 6.0.0 |

## Modules

| Name | Source | Version |
|------|--------|---------|
| <a name="module_this"></a> [this](#module\_this) | ../../ | n/a |

## Resources

| Name | Type |
|------|------|
| [azurerm_log_analytics_workspace.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/log_analytics_workspace) | resource |
| [azurerm_resource_group.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/resource_group) | resource |
| [azurerm_storage_account.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/storage_account) | resource |
| [azurerm_client_config.current](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/data-sources/client_config) | data source |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_loc"></a> [loc](#input\_loc) | Outfix: short Azure region code used in resource names (for example uks). | `string` | `"uks"` | no |
| <a name="input_regions"></a> [regions](#input\_regions) | Map of short region codes to Azure region slugs. | `map(string)` | <pre>{<br/>  "eus": "eastus",<br/>  "euw": "westeurope",<br/>  "uks": "uksouth",<br/>  "ukw": "ukwest"<br/>}</pre> | no |
| <a name="input_short"></a> [short](#input\_short) | Infix: short product code used in resource names. | `string` | `"ldo"` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_assessment_ids"></a> [assessment\_ids](#output\_assessment\_ids) | Map of the caller's key to the assessment id. |
| <a name="output_assessment_policy_ids"></a> [assessment\_policy\_ids](#output\_assessment\_policy\_ids) | Map of the caller's key to the custom control definition id. |
| <a name="output_automation_ids"></a> [automation\_ids](#output\_automation\_ids) | Map of automation name to its id. |
| <a name="output_security_contact_ids"></a> [security\_contact\_ids](#output\_security\_contact\_ids) | Map of contact name to its id. |
| <a name="output_server_vulnerability_assessment_id"></a> [server\_vulnerability\_assessment\_id](#output\_server\_vulnerability\_assessment\_id) | The id of the server vulnerability assessment setting. |
| <a name="output_settings_ids"></a> [settings\_ids](#output\_settings\_ids) | Map of setting name to its id. |
| <a name="output_standard_tier_resource_types"></a> [standard\_tier\_resource\_types](#output\_standard\_tier\_resource\_types) | The resource types on the billable Standard tier. Empty in this example by design. |
| <a name="output_storage_defender_ids"></a> [storage\_defender\_ids](#output\_storage\_defender\_ids) | Map of the caller's key to its id. |
| <a name="output_subscription_pricing_ids"></a> [subscription\_pricing\_ids](#output\_subscription\_pricing\_ids) | Map of resource type to the id of its Defender plan. |
| <a name="output_workspace_id"></a> [workspace\_id](#output\_workspace\_id) | The id of the workspace binding. |
<!-- END_TF_DOCS -->
