locals {
  # The workspace binding and the vulnerability assessment provider are subscription singletons in
  # Azure, so they are modelled as an optional object rather than a map. Converting to a
  # single-entry map keeps for_each everywhere and avoids count, which would make every downstream
  # reference an index rather than a name.
  workspace_map = var.workspace == null ? {} : { this = var.workspace }

  server_vulnerability_assessment_map = (
    var.server_vulnerability_assessment_provider == null
    ? {}
    : { this = var.server_vulnerability_assessment_provider }
  )

  # Resolve each assessment to the id of its definition. policy_key points at a policy this module
  # created, which is what makes Terraform order the two correctly; assessment_policy_id points at
  # one that already exists. The variable's own validation guarantees exactly one is set, so the
  # coalesce below always has a value.
  assessments = {
    for key, assessment in var.assessments : key => merge(assessment, {
      assessment_policy_id = (
        assessment.policy_key == null
        ? assessment.assessment_policy_id
        : azurerm_security_center_assessment_policy.this[assessment.policy_key].id
      )
    })
  }
}

# The Defender plans. Deleting an entry resets that resource type to Free, so removing one from the
# map turns the plan off rather than leaving it alone.
resource "azurerm_security_center_subscription_pricing" "this" {
  for_each = var.subscription_pricing

  resource_type = each.key
  tier          = each.value.tier
  subplan       = each.value.subplan

  dynamic "extension" {
    for_each = each.value.extensions

    content {
      name                            = extension.key
      additional_extension_properties = extension.value.additional_properties
    }
  }
}

# The integration toggles: where Defender for Cloud sends what it finds.
resource "azurerm_security_center_setting" "this" {
  for_each = var.settings

  setting_name = each.key
  enabled      = each.value
}

# Notification recipients. Email only, and no state, which is why anything needing a tracked
# outcome goes through an automation instead.
resource "azurerm_security_center_contact" "this" {
  for_each = var.security_contacts

  name  = each.key
  email = each.value.email
  phone = each.value.phone

  alert_notifications = each.value.alert_notifications
  alerts_to_admins    = each.value.alerts_to_admins
}

# Which workspace Defender for Cloud reports into. A Sentinel workspace only sees this data through
# the Defender for Cloud connector once this binding points at it.
resource "azurerm_security_center_workspace" "this" {
  for_each = local.workspace_map

  scope        = each.value.scope
  workspace_id = each.value.workspace_id
}

resource "azurerm_security_center_server_vulnerability_assessments_setting" "this" {
  for_each = local.server_vulnerability_assessment_map

  vulnerability_assessment_provider = each.value
}

# Workflow automation, which the portal surfaces as Continuous Export. Rules within a rule set are
# ANDed and separate rule sets are ORed, so a source with no rule sets matches everything.
resource "azurerm_security_center_automation" "this" {
  for_each = var.automations

  resource_group_name = each.value.resource_group_name
  location            = each.value.location
  tags                = each.value.tags

  name        = each.key
  description = each.value.description
  enabled     = each.value.enabled
  scopes      = each.value.scopes

  dynamic "action" {
    for_each = each.value.actions

    content {
      resource_id       = action.value.resource_id
      type              = action.value.type
      connection_string = action.value.connection_string
      trigger_url       = action.value.trigger_url
    }
  }

  dynamic "source" {
    for_each = each.value.sources

    content {
      event_source = source.value.event_source

      dynamic "rule_set" {
        for_each = source.value.rule_sets

        content {
          dynamic "rule" {
            for_each = rule_set.value.rules

            content {
              property_path  = rule.value.property_path
              property_type  = rule.value.property_type
              operator       = rule.value.operator
              expected_value = rule.value.expected_value
            }
          }
        }
      }
    }
  }
}

# Custom control definitions. A definition reports nothing on its own; an assessment below is what
# records a result against a resource.
resource "azurerm_security_center_assessment_policy" "this" {
  for_each = var.assessment_policies

  display_name = each.value.display_name
  description  = each.value.description

  severity                = each.value.severity
  categories              = each.value.categories
  threats                 = each.value.threats
  implementation_effort   = each.value.implementation_effort
  user_impact             = each.value.user_impact
  remediation_description = each.value.remediation_description
}

resource "azurerm_security_center_assessment" "this" {
  for_each = local.assessments

  assessment_policy_id = each.value.assessment_policy_id
  target_resource_id   = each.value.target_resource_id
  additional_data      = each.value.additional_data

  status {
    code        = each.value.status.code
    cause       = each.value.status.cause
    description = each.value.status.description
  }
}

# Per storage account overrides. Without override_subscription_settings_enabled the subscription
# plan still wins, so an entry that only sets a scanning flag changes nothing.
resource "azurerm_security_center_storage_defender" "this" {
  for_each = var.storage_defender

  storage_account_id = each.value.storage_account_id

  malware_scanning_on_upload_enabled          = each.value.malware_scanning_on_upload_enabled
  malware_scanning_on_upload_cap_gb_per_month = each.value.malware_scanning_on_upload_cap_gb_per_month
  sensitive_data_discovery_enabled            = each.value.sensitive_data_discovery_enabled
  override_subscription_settings_enabled      = each.value.override_subscription_settings_enabled
  scan_results_event_grid_topic_id            = each.value.scan_results_event_grid_topic_id
}
