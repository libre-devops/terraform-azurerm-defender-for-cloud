# check blocks run after plan and apply and warn without blocking. They are for the configurations
# that are valid, deploy cleanly, and then quietly do nothing, which is the failure mode that costs
# the most time to find.

# A per storage account setting only takes effect when it is declared as an override. Without that
# flag the subscription plan still wins, so an entry that carefully turns malware scanning on
# changes nothing at all and reports no error while doing it.
check "storage_defender_overrides_are_declared" {
  assert {
    condition = alltrue([
      for key, account in var.storage_defender :
      anytrue([
        account.malware_scanning_on_upload_enabled != null,
        account.sensitive_data_discovery_enabled != null,
      ]) ? account.override_subscription_settings_enabled == true : true
    ])
    error_message = "A storage_defender entry sets a scanning flag without override_subscription_settings_enabled, so the subscription plan still decides and the entry has no effect. Set override_subscription_settings_enabled = true, or drop the flags."
  }
}

# Defender for Cloud only lists an automation under Continuous Export when it exports somewhere.
# An automation whose actions are all Logic Apps still runs, but it is invisible in the portal
# surface an operator goes looking in, which makes it very hard to account for later.
check "automations_appear_in_continuous_export" {
  assert {
    condition = alltrue([
      for name, automation in var.automations :
      anytrue([for action in automation.actions : contains(["EventHub", "Workspace"], coalesce(action.type, "LogicApp"))])
    ])
    error_message = "An automation has no EventHub or Workspace action, so it will not appear under Continuous Export in the portal. That is legitimate for a Logic App trigger, but add an export action if you expect to see it there."
  }
}

# The CloudPosture plan is a container: the capabilities that do the work (agentless scanning,
# sensitive data discovery, and the rest) are its extensions. Turning the plan on without naming
# any extension bills for the plan and enables none of them.
check "cloud_posture_enables_its_extensions" {
  assert {
    condition = (
      !contains(keys(var.subscription_pricing), "CloudPosture")
      ? true
      : (
        var.subscription_pricing["CloudPosture"].tier != "Standard"
        ? true
        : length(var.subscription_pricing["CloudPosture"].extensions) > 0
      )
    )
    error_message = "CloudPosture is on the Standard tier with no extensions declared. The plan's capabilities are its extensions, so this bills for the plan without enabling any of them."
  }
}

# Sending alerts to Sentinel is only half the wiring. Without a workspace binding the Defender for
# Cloud data itself has nowhere agreed to land, which is the usual reason a Sentinel connector
# looks healthy and the tables stay empty.
check "sentinel_integration_has_a_workspace" {
  assert {
    condition     = try(var.settings["Sentinel"], false) ? var.workspace != null : true
    error_message = "The Sentinel integration is enabled but var.workspace is unset, so Defender for Cloud is not bound to a workspace. Set var.workspace if you expect its data in a specific Log Analytics workspace."
  }
}
