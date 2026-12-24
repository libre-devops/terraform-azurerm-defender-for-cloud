policytest {
  targets = ["defender_for_cloud.policy.hcl"]
}

# What the module builds when only the required inputs are given.
resource "azurerm_security_center_subscription_pricing" "module_defaults" {
  attrs = {
    resource_type = "VirtualMachines"
    tier          = "Standard"
    extension     = []
  }
}

resource "azurerm_security_center_subscription_pricing" "plan_off" {
  expect_failure = true
  attrs = {
    resource_type = "VirtualMachines"
    tier          = "Free"
    extension     = []
  }
}

# Three old plans were replaced by others, and are right to be off.
resource "azurerm_security_center_subscription_pricing" "container_registry_plan_off" {
  attrs = {
    resource_type = "ContainerRegistry"
    tier          = "Free"
    extension     = []
  }
}

resource "azurerm_security_center_subscription_pricing" "kubernetes_plan_off" {
  attrs = {
    resource_type = "KubernetesService"
    tier          = "Free"
    extension     = []
  }
}

resource "azurerm_security_center_subscription_pricing" "dns_plan_off" {
  attrs = {
    resource_type = "Dns"
    tier          = "Free"
    extension     = []
  }
}

resource "azurerm_security_center_subscription_pricing" "cloud_posture_with_an_extension" {
  attrs = {
    resource_type = "CloudPosture"
    tier          = "Standard"
    extension     = [{ name = "SensitiveDataDiscovery" }]
  }
}

resource "azurerm_security_center_subscription_pricing" "cloud_posture_without_extensions" {
  expect_failure = true
  attrs = {
    resource_type = "CloudPosture"
    tier          = "Standard"
    extension     = []
  }
}

# What the module builds when only the required inputs are given.
resource "azurerm_security_center_contact" "module_defaults" {
  attrs = {
    alert_notifications = true
    alerts_to_admins    = true
  }
}

resource "azurerm_security_center_contact" "contact_not_told" {
  expect_failure = true
  attrs = {
    alert_notifications = false
    alerts_to_admins    = true
  }
}

resource "azurerm_security_center_contact" "admins_not_told" {
  expect_failure = true
  attrs = {
    alert_notifications = true
    alerts_to_admins    = false
  }
}

# What the module builds when only the required inputs are given. The provider fills in false.
resource "azurerm_security_center_storage_defender" "module_defaults" {
  attrs = {
    malware_scanning_on_upload_enabled     = false
    sensitive_data_discovery_enabled       = false
    override_subscription_settings_enabled = false
  }
}

resource "azurerm_security_center_storage_defender" "nothing_set" {
  attrs = {
    malware_scanning_on_upload_enabled     = null
    sensitive_data_discovery_enabled       = null
    override_subscription_settings_enabled = null
  }
}

resource "azurerm_security_center_storage_defender" "override_declared" {
  attrs = {
    malware_scanning_on_upload_enabled     = true
    sensitive_data_discovery_enabled       = true
    override_subscription_settings_enabled = true
  }
}

resource "azurerm_security_center_storage_defender" "malware_scanning_without_override" {
  expect_failure = true
  attrs = {
    malware_scanning_on_upload_enabled     = true
    sensitive_data_discovery_enabled       = false
    override_subscription_settings_enabled = false
  }
}

resource "azurerm_security_center_storage_defender" "data_discovery_without_override" {
  expect_failure = true
  attrs = {
    malware_scanning_on_upload_enabled     = false
    sensitive_data_discovery_enabled       = true
    override_subscription_settings_enabled = null
  }
}
