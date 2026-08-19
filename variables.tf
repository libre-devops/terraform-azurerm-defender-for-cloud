variable "subscription_pricing" {
  description = <<-EOT
    Microsoft Defender for Cloud plans, keyed by the resource type the plan covers. This is the
    coverage lever and the cost lever in one place: moving a type to Standard turns the plan on for
    EVERY resource of that type in the subscription and starts billing immediately.

    Deleting an entry does not leave the plan as it was; the provider resets that resource type to
    Free on destroy, which turns the plan OFF. Removing an entry is therefore a coverage change,
    not a no-op.

    subplan selects a tier within a plan where one exists (for example DefenderForStorageV2 on
    StorageAccounts). Values vary per plan and are not enumerable here, so this module does not
    validate them. Changing subplan replaces the resource.

    extensions turn individual capabilities on within a plan (for example AgentlessVmScanning or
    SensitiveDataDiscovery on CloudPosture). An extension not listed is not enabled.
  EOT

  type = map(object({
    tier    = optional(string, "Standard")
    subplan = optional(string)

    extensions = optional(map(object({
      additional_properties = optional(map(string))
    })), {})
  }))

  default = {}

  validation {
    condition = alltrue([
      for resource_type in keys(var.subscription_pricing) : contains([
        "AI", "Api", "AppServices", "Arm", "CloudPosture", "ContainerRegistry", "Containers",
        "CosmosDbs", "Dns", "KeyVaults", "KubernetesService", "OpenSourceRelationalDatabases",
        "SqlServers", "SqlServerVirtualMachines", "StorageAccounts", "VirtualMachines",
      ], resource_type)
    ])
    error_message = "Each subscription_pricing key must be a supported resource type: AI, Api, AppServices, Arm, CloudPosture, ContainerRegistry, Containers, CosmosDbs, Dns, KeyVaults, KubernetesService, OpenSourceRelationalDatabases, SqlServers, SqlServerVirtualMachines, StorageAccounts, VirtualMachines."
  }

  validation {
    condition     = alltrue([for plan in var.subscription_pricing : contains(["Free", "Standard"], plan.tier)])
    error_message = "subscription_pricing tier must be either Free or Standard."
  }
}

variable "settings" {
  description = <<-EOT
    Defender for Cloud integration toggles, keyed by setting name, with the value being whether the
    integration is enabled. These are the switches that decide where Defender for Cloud sends its
    findings, so they are the ones that quietly break an estate when they drift.

    Sentinel controls bi-directional alert sync with Microsoft Sentinel. MCAS and the WDATP family
    control the Defender for Cloud Apps and Defender for Endpoint integrations.

    Requires Owner on the subscription. Removing an entry disables that setting rather than leaving
    it as it was.
  EOT

  type    = map(bool)
  default = {}

  validation {
    condition = alltrue([
      for setting_name in keys(var.settings) : contains([
        "MCAS", "Sentinel", "WDATP", "WDATP_EXCLUDE_LINUX_PUBLIC_PREVIEW", "WDATP_UNIFIED_SOLUTION",
      ], setting_name)
    ])
    error_message = "Each settings key must be one of MCAS, Sentinel, WDATP, WDATP_EXCLUDE_LINUX_PUBLIC_PREVIEW, WDATP_UNIFIED_SOLUTION."
  }
}

variable "security_contacts" {
  description = <<-EOT
    Security contacts, keyed by contact name. These receive Defender for Cloud alert notifications.

    A contact is a notification path, not a ticketing path: it emails a human and carries no state.
    Where an alert must produce a tracked outcome, wire the alert into a workflow through
    var.automations instead, and treat the contact as the human courtesy copy.

    Requires Owner on the subscription.
  EOT

  type = map(object({
    email = string
    phone = optional(string)

    alert_notifications = optional(bool, true)
    alerts_to_admins    = optional(bool, true)
  }))

  default = {}

  validation {
    condition     = alltrue([for contact in var.security_contacts : can(regex("^[^@[:space:]]+@[^@[:space:]]+\\.[^@[:space:]]+$", contact.email))])
    error_message = "Each security_contacts email must be a single valid email address."
  }
}

variable "workspace" {
  description = <<-EOT
    The Log Analytics workspace Defender for Cloud reports into, or null to leave the setting
    unmanaged. scope is the subscription or management group the binding applies to.

    Set this when you want Defender for Cloud data landing in your own workspace rather than the
    default one, which is the prerequisite for a Sentinel workspace seeing that data through the
    Defender for Cloud connector.

    Requires Owner on the subscription.
  EOT

  type = object({
    scope        = string
    workspace_id = string
  })

  default = null
}

variable "server_vulnerability_assessment_provider" {
  description = <<-EOT
    The vulnerability assessment provider for servers, or null to leave the setting unmanaged.
    MdeTvm (Defender for Endpoint threat and vulnerability management) is the only supported value
    since the retirement of the third party scanners.

    Requires Owner on the subscription. Removing this disables the setting.
  EOT

  type    = string
  default = null

  validation {
    condition     = var.server_vulnerability_assessment_provider == null ? true : var.server_vulnerability_assessment_provider == "MdeTvm"
    error_message = "server_vulnerability_assessment_provider must be MdeTvm, or null to leave it unmanaged."
  }
}

variable "automations" {
  description = <<-EOT
    Workflow automations (the portal calls this Continuous Export), keyed by automation name. This
    is the Defender for Cloud equivalent of a Sentinel automation rule: it matches findings and
    sends them somewhere.

    A source names the kind of data that triggers the automation. Its rule_sets filter that data:
    rules WITHIN a rule set are ANDed, and separate rule sets are ORed. A source with no rule sets
    matches everything of that kind, which is usually what you want for an export and rarely what
    you want for a Logic App.

    An action names where the data goes. Workspace and EventHub are exports; LogicApp is the one
    that runs something. A LogicApp action needs trigger_url and an EventHub action needs
    connection_string, both of which are secrets, so pass them from a data source or key vault
    rather than a literal.

    For the automation to appear in the portal under Continuous Export, at least one action must be
    a Workspace or EventHub export.
  EOT

  type = map(object({
    resource_group_name = string
    location            = string
    tags                = optional(map(string))

    description = optional(string)
    enabled     = optional(bool, true)
    scopes      = list(string)

    actions = list(object({
      resource_id       = string
      type              = optional(string)
      connection_string = optional(string)
      trigger_url       = optional(string)
    }))

    sources = list(object({
      event_source = string

      rule_sets = optional(list(object({
        rules = list(object({
          property_path  = string
          property_type  = string
          operator       = string
          expected_value = string
        }))
      })), [])
    }))
  }))

  default = {}

  validation {
    condition     = alltrue([for automation in var.automations : length(automation.scopes) > 0])
    error_message = "Each automation needs at least one scope, either a subscription id or a resource group id beneath it."
  }

  validation {
    condition     = alltrue([for automation in var.automations : length(automation.actions) > 0])
    error_message = "Each automation needs at least one action."
  }

  validation {
    condition     = alltrue([for automation in var.automations : length(automation.sources) > 0])
    error_message = "Each automation needs at least one source."
  }

  validation {
    condition = alltrue([
      for source in flatten([for automation in var.automations : automation.sources]) : contains([
        "Alerts", "Assessments", "AssessmentsSnapshot", "RegulatoryComplianceAssessment",
        "RegulatoryComplianceAssessmentSnapshot", "SecureScoreControls", "SecureScoreControlsSnapshot",
        "SecureScores", "SecureScoresSnapshot", "SubAssessments", "SubAssessmentsSnapshot",
      ], source.event_source)
    ])
    error_message = "Each automation source event_source must be one of Alerts, Assessments, AssessmentsSnapshot, RegulatoryComplianceAssessment, RegulatoryComplianceAssessmentSnapshot, SecureScoreControls, SecureScoreControlsSnapshot, SecureScores, SecureScoresSnapshot, SubAssessments, SubAssessmentsSnapshot."
  }

  validation {
    condition = alltrue([
      for action in flatten([for automation in var.automations : automation.actions]) :
      action.type == null ? true : contains(["EventHub", "LogicApp", "Workspace"], action.type)
    ])
    error_message = "Each automation action type must be one of EventHub, LogicApp, Workspace."
  }

  # The provider accepts an action missing its transport detail and the deployment then fails in
  # Azure, so catch it at plan time instead. The nested conditional is deliberate: Terraform does
  # not short-circuit && or ||, so guarding with a conditional is the only safe form here.
  validation {
    condition = alltrue([
      for action in flatten([for automation in var.automations : automation.actions]) :
      action.type == "EventHub" ? action.connection_string != null : true
    ])
    error_message = "An automation action of type EventHub needs a connection_string."
  }

  validation {
    condition = alltrue([
      for action in flatten([for automation in var.automations : automation.actions]) :
      action.type == "LogicApp" ? action.trigger_url != null : true
    ])
    error_message = "An automation action of type LogicApp needs a trigger_url."
  }

  validation {
    condition = alltrue([
      for rule in flatten([
        for automation in var.automations : [
          for source in automation.sources : [
            for rule_set in source.rule_sets : rule_set.rules
          ]
        ]
      ]) : contains(["Boolean", "Integer", "Number", "String"], rule.property_type)
    ])
    error_message = "Each automation rule property_type must be one of Boolean, Integer, Number, String."
  }

  validation {
    condition = alltrue([
      for rule in flatten([
        for automation in var.automations : [
          for source in automation.sources : [
            for rule_set in source.rule_sets : rule_set.rules
          ]
        ]
        ]) : contains([
        "Contains", "EndsWith", "Equals", "GreaterThan", "GreaterThanOrEqualTo", "LesserThan",
        "LesserThanOrEqualTo", "NotEquals", "StartsWith",
      ], rule.operator)
    ])
    error_message = "Each automation rule operator must be one of Contains, EndsWith, Equals, GreaterThan, GreaterThanOrEqualTo, LesserThan, LesserThanOrEqualTo, NotEquals, StartsWith."
  }
}

variable "assessment_policies" {
  description = <<-EOT
    Custom assessment definitions, keyed by a caller chosen key. An assessment policy is the
    DEFINITION of a control: what it checks, how bad it is, and how to fix it. It puts your own
    controls into the same posture surface as the Microsoft ones.

    A definition on its own reports nothing. Pair it with an entry in var.assessments, which is what
    records a result against a specific resource.
  EOT

  type = map(object({
    display_name = string
    description  = string

    severity                = optional(string, "Medium")
    categories              = optional(set(string))
    threats                 = optional(set(string))
    implementation_effort   = optional(string)
    user_impact             = optional(string)
    remediation_description = optional(string)
  }))

  default = {}

  validation {
    condition     = alltrue([for policy in var.assessment_policies : contains(["High", "Low", "Medium"], policy.severity)])
    error_message = "assessment_policies severity must be one of High, Low, Medium."
  }

  validation {
    condition = alltrue([
      for policy in var.assessment_policies :
      policy.categories == null ? true : alltrue([
        for category in policy.categories :
        contains(["Compute", "Data", "IdentityAndAccess", "IoT", "Networking", "Unknown"], category)
      ])
    ])
    error_message = "assessment_policies categories must be drawn from Compute, Data, IdentityAndAccess, IoT, Networking, Unknown."
  }

  validation {
    condition = alltrue([
      for policy in var.assessment_policies :
      policy.threats == null ? true : alltrue([
        for threat in policy.threats : contains([
          "AccountBreach", "DataExfiltration", "DataSpillage", "DenialOfService",
          "ElevationOfPrivilege", "MaliciousInsider", "MissingCoverage", "ThreatResistance",
        ], threat)
      ])
    ])
    error_message = "assessment_policies threats must be drawn from AccountBreach, DataExfiltration, DataSpillage, DenialOfService, ElevationOfPrivilege, MaliciousInsider, MissingCoverage, ThreatResistance."
  }

  validation {
    condition = alltrue([
      for policy in var.assessment_policies :
      policy.implementation_effort == null ? true : contains(["High", "Low", "Moderate"], policy.implementation_effort)
    ])
    error_message = "assessment_policies implementation_effort must be one of High, Low, Moderate."
  }

  validation {
    condition = alltrue([
      for policy in var.assessment_policies :
      policy.user_impact == null ? true : contains(["High", "Low", "Moderate"], policy.user_impact)
    ])
    error_message = "assessment_policies user_impact must be one of High, Low, Moderate."
  }
}

variable "assessments" {
  description = <<-EOT
    Assessment results, keyed by a caller chosen key. An assessment records the outcome of a control
    against one target resource.

    Name the definition with policy_key to use a policy this module created, which is what wires the
    dependency correctly; or with assessment_policy_id to point at a definition that already exists.
    Exactly one of the two is required.

    status code is Healthy, Unhealthy or NotApplicable. Anything other than Healthy should carry a
    cause and description, because that text is what an operator reads in the portal and it is the
    only explanation they get.
  EOT

  type = map(object({
    target_resource_id = string

    policy_key           = optional(string)
    assessment_policy_id = optional(string)

    status = object({
      code        = string
      cause       = optional(string)
      description = optional(string)
    })

    additional_data = optional(map(string))
  }))

  default = {}

  validation {
    condition = alltrue([
      for assessment in var.assessments :
      (assessment.policy_key == null) != (assessment.assessment_policy_id == null)
    ])
    error_message = "Each assessment needs exactly one of policy_key (a key in assessment_policies) or assessment_policy_id (an existing definition), not both and not neither."
  }

  # Cross-variable validation, which needs Terraform 1.9 or later. Without it a policy_key naming a
  # policy that does not exist fails during plan with an index error that names neither variable.
  validation {
    condition = alltrue([
      for assessment in var.assessments :
      assessment.policy_key == null ? true : contains(keys(var.assessment_policies), assessment.policy_key)
    ])
    error_message = "An assessment names a policy_key that is not a key in assessment_policies. Use an existing key, or set assessment_policy_id to point at a definition this module does not manage."
  }

  validation {
    condition     = alltrue([for assessment in var.assessments : contains(["Healthy", "NotApplicable", "Unhealthy"], assessment.status.code)])
    error_message = "assessments status code must be one of Healthy, NotApplicable, Unhealthy."
  }
}

variable "storage_defender" {
  description = <<-EOT
    Per storage account Defender settings, keyed by a caller chosen key. Use this to turn malware
    scanning and sensitive data discovery on for a specific account, or to opt one account out of
    the subscription default.

    override_subscription_settings_enabled is the switch that decides whether this entry is an
    override at all. Leave it off and the subscription plan wins.

    malware_scanning_on_upload_cap_gb_per_month caps spend on that account. It is a cap, not a
    budget alert: scanning stops for the rest of the month once it is reached, so a low cap silently
    stops scanning rather than warning anyone.
  EOT

  type = map(object({
    storage_account_id = string

    malware_scanning_on_upload_enabled          = optional(bool)
    malware_scanning_on_upload_cap_gb_per_month = optional(number)
    sensitive_data_discovery_enabled            = optional(bool)
    override_subscription_settings_enabled      = optional(bool)
    scan_results_event_grid_topic_id            = optional(string)
  }))

  default = {}

  validation {
    condition = alltrue([
      for account in var.storage_defender :
      account.malware_scanning_on_upload_cap_gb_per_month == null ? true : account.malware_scanning_on_upload_cap_gb_per_month > 0
    ])
    error_message = "malware_scanning_on_upload_cap_gb_per_month must be greater than zero when set. Use malware_scanning_on_upload_enabled = false to turn scanning off."
  }
}
