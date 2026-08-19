output "security_contact_ids" {
  description = "Map of contact name to its id."
  value       = module.this.security_contact_ids
}

output "standard_tier_resource_types" {
  description = "The resource types on the billable Standard tier. Empty here, which is the point of the minimal example."
  value       = module.this.standard_tier_resource_types
}
