output "subscription_pricing" {
  description = "The full Defender plan objects, keyed by resource type."
  value       = azurerm_security_center_subscription_pricing.this
}

output "subscription_pricing_ids" {
  description = "Map of resource type to the id of its Defender plan."
  value       = { for resource_type, plan in azurerm_security_center_subscription_pricing.this : resource_type => plan.id }
}

output "standard_tier_resource_types" {
  description = "The resource types currently on the Standard (billable) tier. Useful as the input to a cost report, and as the thing to diff in a pull request when a plan changes."
  value       = sort([for resource_type, plan in azurerm_security_center_subscription_pricing.this : resource_type if plan.tier == "Standard"])
}

output "settings" {
  description = "The full integration toggle objects, keyed by setting name."
  value       = azurerm_security_center_setting.this
}

output "settings_ids" {
  description = "Map of setting name to its id."
  value       = { for setting_name, setting in azurerm_security_center_setting.this : setting_name => setting.id }
}

output "security_contacts" {
  description = "The full security contact objects, keyed by contact name."
  value       = azurerm_security_center_contact.this
}

output "security_contact_ids" {
  description = "Map of contact name to its id."
  value       = { for name, contact in azurerm_security_center_contact.this : name => contact.id }
}

output "workspace" {
  description = "The workspace binding object, or null when the binding is unmanaged."
  value       = try(azurerm_security_center_workspace.this["this"], null)
}

output "workspace_id" {
  description = "The id of the workspace binding, or null when the binding is unmanaged."
  value       = try(azurerm_security_center_workspace.this["this"].id, null)
}

output "server_vulnerability_assessment" {
  description = "The server vulnerability assessment setting object, or null when unmanaged."
  value       = try(azurerm_security_center_server_vulnerability_assessments_setting.this["this"], null)
}

output "server_vulnerability_assessment_id" {
  description = "The id of the server vulnerability assessment setting, or null when unmanaged."
  value       = try(azurerm_security_center_server_vulnerability_assessments_setting.this["this"].id, null)
}

output "automations" {
  description = "The full workflow automation objects, keyed by automation name."
  value       = azurerm_security_center_automation.this
  sensitive   = true
}

output "automation_ids" {
  description = "Map of automation name to its id. Not sensitive, unlike the automation objects themselves, which carry the trigger URLs and connection strings."
  value       = { for name, automation in azurerm_security_center_automation.this : name => automation.id }
}

output "assessment_policies" {
  description = "The full custom assessment definition objects, keyed by the caller's key."
  value       = azurerm_security_center_assessment_policy.this
}

output "assessment_policy_ids" {
  description = "Map of the caller's key to the definition id. Pass one of these to another module that records assessments against the same control."
  value       = { for key, policy in azurerm_security_center_assessment_policy.this : key => policy.id }
}

output "assessment_policy_names" {
  description = "Map of the caller's key to the generated definition name, which Azure allocates rather than accepting from the caller."
  value       = { for key, policy in azurerm_security_center_assessment_policy.this : key => policy.name }
}

output "assessments" {
  description = "The full assessment result objects, keyed by the caller's key."
  value       = azurerm_security_center_assessment.this
}

output "assessment_ids" {
  description = "Map of the caller's key to the assessment id."
  value       = { for key, assessment in azurerm_security_center_assessment.this : key => assessment.id }
}

output "storage_defender" {
  description = "The full per storage account Defender objects, keyed by the caller's key."
  value       = azurerm_security_center_storage_defender.this
}

output "storage_defender_ids" {
  description = "Map of the caller's key to its id."
  value       = { for key, defender in azurerm_security_center_storage_defender.this : key => defender.id }
}
