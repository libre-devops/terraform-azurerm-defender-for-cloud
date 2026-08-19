output "subscription_pricing_ids" {
  description = "Map of resource type to the id of its Defender plan."
  value       = module.this.subscription_pricing_ids
}

output "standard_tier_resource_types" {
  description = "The resource types on the billable Standard tier. Empty in this example by design."
  value       = module.this.standard_tier_resource_types
}

output "settings_ids" {
  description = "Map of setting name to its id."
  value       = module.this.settings_ids
}

output "security_contact_ids" {
  description = "Map of contact name to its id."
  value       = module.this.security_contact_ids
}

output "workspace_id" {
  description = "The id of the workspace binding."
  value       = module.this.workspace_id
}

output "server_vulnerability_assessment_id" {
  description = "The id of the server vulnerability assessment setting."
  value       = module.this.server_vulnerability_assessment_id
}

output "automation_ids" {
  description = "Map of automation name to its id."
  value       = module.this.automation_ids
}

output "assessment_policy_ids" {
  description = "Map of the caller's key to the custom control definition id."
  value       = module.this.assessment_policy_ids
}

output "assessment_ids" {
  description = "Map of the caller's key to the assessment id."
  value       = module.this.assessment_ids
}

output "storage_defender_ids" {
  description = "Map of the caller's key to its id."
  value       = module.this.storage_defender_ids
}
