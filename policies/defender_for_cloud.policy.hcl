# Defender for Cloud settings that leave a gap when they are wrong. In an HCP Terraform or Terraform Enterprise
# policy set they check every azurerm_security_center_subscription_pricing, azurerm_security_center_contact and
# azurerm_security_center_storage_defender in a plan, whichever module or resource block it comes from.
policy {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 5.0.0, < 6.0.0"
    }
  }
}

resource_policy "azurerm_security_center_subscription_pricing" "defender_plan_on" {
  enforcement_level = "advisory"

  # Containers replaced the first two of these plans and VirtualMachines the third, so they belong on Free.
  filter = attrs.resource_type != "ContainerRegistry" && attrs.resource_type != "KubernetesService" && attrs.resource_type != "Dns"

  enforce {
    condition     = attrs.tier == "Standard"
    error_message = "Set tier to Standard, so that the Defender plan covers this resource type. Standard is billed: ignore this where you leave the plan off on purpose."
  }
}

resource_policy "azurerm_security_center_subscription_pricing" "cloud_posture_has_extensions" {
  enforcement_level = "advisory"

  filter = attrs.resource_type == "CloudPosture" && attrs.tier == "Standard"

  enforce {
    condition     = core::length(attrs.extension) > 0
    error_message = "Add an extension block for each capability you want in the CloudPosture plan, such as AgentlessVmScanning or SensitiveDataDiscovery. An extension that is not listed stays off."
  }
}

resource_policy "azurerm_security_center_contact" "contact_gets_alerts" {
  enforcement_level = "advisory"

  enforce {
    condition     = attrs.alert_notifications == true
    error_message = "Set alert_notifications to true, so that the security contact is told about alerts."
  }
}

resource_policy "azurerm_security_center_contact" "admins_get_alerts" {
  enforcement_level = "advisory"

  enforce {
    condition     = attrs.alerts_to_admins == true
    error_message = "Set alerts_to_admins to true, so that the subscription's administrators are told about alerts as well. Ignore this if alerts go to a security team that passes them on."
  }
}

resource_policy "azurerm_security_center_storage_defender" "storage_override_declared" {
  enforcement_level = "advisory"

  locals {
    turns_scanning_on = attrs.malware_scanning_on_upload_enabled == true || attrs.sensitive_data_discovery_enabled == true
  }

  enforce {
    condition     = local.turns_scanning_on ? attrs.override_subscription_settings_enabled == true : true
    error_message = "Set override_subscription_settings_enabled to true, so that the scanning turned on here is not overruled by the subscription's own Defender for Storage settings."
  }
}
