# Plan-time tests for the module. The azurerm provider is mocked, so no credentials, no features
# block, and no cloud calls are needed:
#   terraform init -backend=false && terraform test

# The assessment policy needs a shaped mock id. The provider parses assessment_policy_id as a real
# Azure resource id before it sends anything, so the random string the mock would otherwise generate
# fails validation locally and the test never reaches its assertion.
mock_provider "azurerm" {
  mock_resource "azurerm_security_center_assessment_policy" {
    defaults = {
      id   = "/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.Security/assessmentMetadata/11111111-1111-1111-1111-111111111111"
      name = "11111111-1111-1111-1111-111111111111"
    }
  }
}

# ---------------------------------------------------------------------------------------------
# Defaults. Every input is optional, so an empty call is valid and creates nothing. This matters
# because the module is composed into estates that enable one part of Defender for Cloud at a time.
# ---------------------------------------------------------------------------------------------
run "empty_call_creates_nothing" {
  command = plan

  assert {
    condition     = length(azurerm_security_center_subscription_pricing.this) == 0
    error_message = "An empty call should create no Defender plans."
  }

  assert {
    condition     = length(azurerm_security_center_setting.this) == 0
    error_message = "An empty call should create no settings."
  }

  assert {
    condition     = length(azurerm_security_center_workspace.this) == 0
    error_message = "An empty call should not bind a workspace."
  }

  assert {
    condition     = length(azurerm_security_center_server_vulnerability_assessments_setting.this) == 0
    error_message = "An empty call should not manage the vulnerability assessment provider."
  }
}

# ---------------------------------------------------------------------------------------------
# Pricing plans.
# ---------------------------------------------------------------------------------------------
run "pricing_is_keyed_by_resource_type_and_defaults_to_standard" {
  command = plan

  variables {
    subscription_pricing = {
      VirtualMachines = {}
      StorageAccounts = { subplan = "DefenderForStorageV2" }
      Arm             = { tier = "Free" }
    }
  }

  assert {
    condition     = azurerm_security_center_subscription_pricing.this["VirtualMachines"].resource_type == "VirtualMachines"
    error_message = "The map key should become the resource_type, so a plan cannot be declared twice for one type."
  }

  assert {
    condition     = azurerm_security_center_subscription_pricing.this["VirtualMachines"].tier == "Standard"
    error_message = "tier should default to Standard, because an entry in this map is a request to enable a plan."
  }

  assert {
    condition     = azurerm_security_center_subscription_pricing.this["Arm"].tier == "Free"
    error_message = "An explicit Free tier should be honoured."
  }

  assert {
    condition     = azurerm_security_center_subscription_pricing.this["StorageAccounts"].subplan == "DefenderForStorageV2"
    error_message = "subplan should pass through unvalidated, because its values vary per plan."
  }
}

run "standard_tier_output_lists_only_billable_plans" {
  command = plan

  variables {
    subscription_pricing = {
      VirtualMachines = {}
      CloudPosture    = { tier = "Free" }
      KeyVaults       = {}
    }
  }

  assert {
    condition     = output.standard_tier_resource_types == tolist(["KeyVaults", "VirtualMachines"])
    error_message = "standard_tier_resource_types should list the billable plans in sorted order and exclude Free ones."
  }
}

run "rejects_an_unknown_resource_type" {
  command = plan

  variables {
    subscription_pricing = {
      NotAResourceType = {}
    }
  }

  expect_failures = [var.subscription_pricing]
}

run "rejects_an_unknown_tier" {
  command = plan

  variables {
    subscription_pricing = {
      VirtualMachines = { tier = "Premium" }
    }
  }

  expect_failures = [var.subscription_pricing]
}

# ---------------------------------------------------------------------------------------------
# Singletons. The workspace binding and the vulnerability provider are subscription-wide in Azure,
# so they are optional objects that become a single-entry map rather than a count.
# ---------------------------------------------------------------------------------------------
run "workspace_binding_is_created_when_set" {
  command = plan

  variables {
    workspace = {
      scope        = "/subscriptions/00000000-0000-0000-0000-000000000000"
      workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-mdc/providers/Microsoft.OperationalInsights/workspaces/law-ldo-uks-tst-mdc"
    }

    server_vulnerability_assessment_provider = "MdeTvm"
  }

  assert {
    condition     = length(azurerm_security_center_workspace.this) == 1
    error_message = "A workspace object should produce exactly one binding."
  }

  assert {
    condition     = azurerm_security_center_workspace.this["this"].scope == "/subscriptions/00000000-0000-0000-0000-000000000000"
    error_message = "The workspace binding should carry the requested scope."
  }

  assert {
    condition     = azurerm_security_center_server_vulnerability_assessments_setting.this["this"].vulnerability_assessment_provider == "MdeTvm"
    error_message = "The vulnerability assessment provider should be set to MdeTvm."
  }
}

run "rejects_a_retired_vulnerability_provider" {
  command = plan

  variables {
    server_vulnerability_assessment_provider = "Qualys"
  }

  expect_failures = [var.server_vulnerability_assessment_provider]
}

# ---------------------------------------------------------------------------------------------
# Assessments. policy_key is the composition path: it wires an assessment to a definition this
# module created, so Terraform orders the two without a depends_on.
# ---------------------------------------------------------------------------------------------
# This one applies rather than plans. The definition's id is computed, so the wiring it exists to
# prove is unknowable at plan time. The provider is mocked, so the apply is still entirely offline.
run "assessment_resolves_its_policy_key_to_a_definition_id" {
  command = apply

  variables {
    assessment_policies = {
      byod-encryption = {
        display_name = "Managed disks should use a customer managed key"
        description  = "Disks holding regulated data are encrypted with a key the organisation controls."
        severity     = "High"
        categories   = ["Compute"]
      }
    }

    assessments = {
      byod-encryption-vm01 = {
        target_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-mdc/providers/Microsoft.Compute/virtualMachines/vm-ldo-uks-tst-01"
        policy_key         = "byod-encryption"

        status = {
          code        = "Unhealthy"
          cause       = "PlatformManagedKey"
          description = "The disk is encrypted with a platform managed key rather than a customer managed one."
        }
      }
    }
  }

  assert {
    condition     = azurerm_security_center_assessment.this["byod-encryption-vm01"].assessment_policy_id == azurerm_security_center_assessment_policy.this["byod-encryption"].id
    error_message = "An assessment naming a policy_key should resolve to that definition's id, which is what orders the two correctly."
  }

  assert {
    condition     = azurerm_security_center_assessment_policy.this["byod-encryption"].severity == "High"
    error_message = "The definition should carry the requested severity."
  }
}

run "rejects_an_assessment_naming_a_policy_that_does_not_exist" {
  command = plan

  variables {
    assessments = {
      orphan = {
        target_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-mdc/providers/Microsoft.Compute/virtualMachines/vm-ldo-uks-tst-01"
        policy_key         = "no-such-policy"

        status = { code = "Healthy" }
      }
    }
  }

  expect_failures = [var.assessments]
}

run "rejects_an_assessment_naming_both_a_key_and_an_id" {
  command = plan

  variables {
    assessment_policies = {
      real-policy = {
        display_name = "A definition"
        description  = "A definition that exists."
      }
    }

    assessments = {
      ambiguous = {
        target_resource_id   = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-mdc/providers/Microsoft.Compute/virtualMachines/vm-ldo-uks-tst-01"
        policy_key           = "real-policy"
        assessment_policy_id = "/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.Security/assessmentMetadata/other"

        status = { code = "Healthy" }
      }
    }
  }

  expect_failures = [var.assessments]
}

# ---------------------------------------------------------------------------------------------
# Automations. The transport detail is required per action type, and the provider does not enforce
# it, so the module has to.
# ---------------------------------------------------------------------------------------------
run "automation_builds_its_nested_blocks" {
  command = plan

  variables {
    automations = {
      "export-high-alerts" = {
        resource_group_name = "rg-ldo-uks-tst-mdc"
        location            = "uksouth"
        tags                = { environment = "tst" }

        description = "Exports High severity Defender for Cloud alerts to the SOC workspace."
        scopes      = ["/subscriptions/00000000-0000-0000-0000-000000000000"]

        actions = [
          {
            resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-mdc/providers/Microsoft.OperationalInsights/workspaces/law-ldo-uks-tst-mdc"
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
  }

  assert {
    condition     = azurerm_security_center_automation.this["export-high-alerts"].name == "export-high-alerts"
    error_message = "The map key should become the automation name."
  }

  assert {
    condition     = azurerm_security_center_automation.this["export-high-alerts"].enabled == true
    error_message = "enabled should default to true."
  }

  assert {
    condition     = length(azurerm_security_center_automation.this["export-high-alerts"].source) == 1
    error_message = "The automation should carry exactly one source block."
  }

  assert {
    condition     = length(azurerm_security_center_automation.this["export-high-alerts"].action) == 1
    error_message = "The automation should carry exactly one action block."
  }
}

run "rejects_an_event_hub_action_without_a_connection_string" {
  command = plan

  variables {
    automations = {
      "broken-export" = {
        resource_group_name = "rg-ldo-uks-tst-mdc"
        location            = "uksouth"

        scopes = ["/subscriptions/00000000-0000-0000-0000-000000000000"]

        actions = [
          {
            resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-mdc/providers/Microsoft.EventHub/namespaces/evhns-ldo-uks-tst/eventhubs/evh-mdc"
            type        = "EventHub"
          },
        ]

        sources = [{ event_source = "Alerts" }]
      }
    }
  }

  expect_failures = [var.automations]
}

run "rejects_an_unknown_event_source" {
  command = plan

  variables {
    automations = {
      "broken-source" = {
        resource_group_name = "rg-ldo-uks-tst-mdc"
        location            = "uksouth"

        scopes = ["/subscriptions/00000000-0000-0000-0000-000000000000"]

        actions = [
          {
            resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-mdc/providers/Microsoft.OperationalInsights/workspaces/law-ldo-uks-tst-mdc"
            type        = "Workspace"
          },
        ]

        sources = [{ event_source = "Everything" }]
      }
    }
  }

  expect_failures = [var.automations]
}

# ---------------------------------------------------------------------------------------------
# Settings and contacts.
# ---------------------------------------------------------------------------------------------
run "settings_and_contacts_are_keyed_by_their_natural_identity" {
  command = plan

  variables {
    settings = {
      Sentinel = true
      MCAS     = false
    }

    workspace = {
      scope        = "/subscriptions/00000000-0000-0000-0000-000000000000"
      workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-mdc/providers/Microsoft.OperationalInsights/workspaces/law-ldo-uks-tst-mdc"
    }

    security_contacts = {
      soc = {
        email = "soc@example.com"
        phone = "+441234567890"
      }
    }
  }

  assert {
    condition     = azurerm_security_center_setting.this["Sentinel"].enabled == true
    error_message = "The Sentinel integration should be enabled."
  }

  assert {
    condition     = azurerm_security_center_setting.this["MCAS"].enabled == false
    error_message = "A setting mapped to false should be explicitly disabled rather than omitted."
  }

  assert {
    condition     = azurerm_security_center_contact.this["soc"].alert_notifications == true
    error_message = "alert_notifications should default to true, since a contact exists to be notified."
  }
}

run "rejects_a_malformed_contact_email" {
  command = plan

  variables {
    security_contacts = {
      soc = { email = "not-an-email" }
    }
  }

  expect_failures = [var.security_contacts]
}

run "rejects_an_unknown_setting_name" {
  command = plan

  variables {
    settings = {
      NotASetting = true
    }
  }

  expect_failures = [var.settings]
}

# ---------------------------------------------------------------------------------------------
# Storage defender.
# ---------------------------------------------------------------------------------------------
run "storage_defender_passes_its_settings_through" {
  command = plan

  variables {
    storage_defender = {
      logs = {
        storage_account_id                          = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-mdc/providers/Microsoft.Storage/storageAccounts/saldouksmdc001"
        malware_scanning_on_upload_enabled          = true
        malware_scanning_on_upload_cap_gb_per_month = 500
        override_subscription_settings_enabled      = true
      }
    }
  }

  assert {
    condition     = azurerm_security_center_storage_defender.this["logs"].malware_scanning_on_upload_cap_gb_per_month == 500
    error_message = "The monthly scanning cap should pass through."
  }

  assert {
    condition     = azurerm_security_center_storage_defender.this["logs"].override_subscription_settings_enabled == true
    error_message = "The override flag should pass through, since without it the entry has no effect."
  }
}

run "rejects_a_zero_scanning_cap" {
  command = plan

  variables {
    storage_defender = {
      logs = {
        storage_account_id                          = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-mdc/providers/Microsoft.Storage/storageAccounts/saldouksmdc001"
        malware_scanning_on_upload_cap_gb_per_month = 0
      }
    }
  }

  expect_failures = [var.storage_defender]
}
