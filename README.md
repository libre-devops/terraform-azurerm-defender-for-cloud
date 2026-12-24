<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform Azure Defender for Cloud

Microsoft Defender for Cloud as code: plans, integrations, contacts, continuous export, and custom
controls, behind one validated map per concern.

[![CI](https://github.com/libre-devops/terraform-azurerm-defender-for-cloud/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-azurerm-defender-for-cloud/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-azurerm-defender-for-cloud?sort=semver&label=release)](https://github.com/libre-devops/terraform-azurerm-defender-for-cloud/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-azurerm-defender-for-cloud)](./LICENSE)

---

## Overview

Defender for Cloud is configured in a handful of unrelated places, most of them subscription
singletons with no name of their own, which is why so much of it ends up set by hand in the portal
and then drifts. This module covers the nine writable resources as one composable call.

- **Plans are keyed by resource type.** `subscription_pricing` is a map whose key IS the resource
  type, so a plan cannot be declared twice for one type and the classic duplicate-entry collapse
  cannot happen. `standard_tier_resource_types` is exported separately, because the set of billable
  plans is the thing worth reviewing in a pull request.
- **Removing an entry is a change, not a no-op.** Deleting a `subscription_pricing` entry resets
  that type to `Free`, which turns the plan OFF. Deleting a `settings` entry disables the
  integration. Both are documented on the variables rather than discovered in production.
- **Assessments compose with their definitions.** An entry in `assessments` names a `policy_key`
  from `assessment_policies`, and the module resolves it to the generated id. That is what orders
  the two correctly without a hand-maintained `depends_on`. A cross-variable validation catches a
  key that does not exist at plan time, rather than letting it surface as an index error naming
  neither variable.
- **The gotchas are enforced, not described.** An `EventHub` action without a connection string and
  a `LogicApp` action without a trigger URL both fail at plan, because the provider accepts them
  and Azure rejects them. `check` blocks warn about the configurations that deploy cleanly and then
  do nothing: a storage override that was never declared as an override, an automation that will
  not appear under Continuous Export, `CloudPosture` enabled with no extensions, and the Sentinel
  integration enabled with no workspace bound.

### What is deliberately not here

- **`azurerm_security_center_auto_provisioning`** no longer exists in azurerm 5, which this module
  requires, because Microsoft retired Log Analytics agent auto-provisioning in November 2024.
- **`azurerm_security_center_server_vulnerability_assessment_virtual_machine`** is per virtual
  machine, and the subscription level setting now accepts only `MdeTvm`, so the per-VM third party
  scanner path is legacy. It belongs with the resource it targets.

### Permissions

`settings`, `security_contacts`, `workspace` and `server_vulnerability_assessment_provider` all
require **Owner** on the subscription. Contributor is not enough, and the failure is a plain
authorization error that does not say which of them caused it.

## Usage

```hcl
module "defender_for_cloud" {
  source  = "libre-devops/defender-for-cloud/azurerm"
  version = "~> 1.0"

  subscription_pricing = {
    VirtualMachines = {}
    StorageAccounts = { subplan = "DefenderForStorageV2" }
    KeyVaults       = {}
    Arm             = {}
  }

  settings = {
    Sentinel = true
  }

  workspace = {
    scope        = "/subscriptions/${data.azurerm_client_config.current.subscription_id}"
    workspace_id = module.law.workspace_ids["law-ldo-uks-prd-soc"]
  }

  security_contacts = {
    soc = { email = "soc@example.com" }
  }
}
```

## Examples

- [`examples/minimal`](./examples/minimal) - the smallest valid call, and deliberately the least
  invasive one: a single security contact, no plan changes, nothing billable.
- [`examples/complete`](./examples/complete) - every supported input exercised, with its supporting
  workspace and storage account, applying and destroying in one run. Plans are pinned to `Free`
  because an unattended example must not start billing.

## Terraform policy

[`policies`](./policies) holds [Terraform policies](https://developer.hashicorp.com/terraform/policy) for
the resources this module manages. In an HCP Terraform or Terraform Enterprise policy set they check
every plan, whichever module or resource block a resource comes from.

| Policy | Resource | What it asks for |
|--------|----------|------------------|
| `defender_plan_on` | `azurerm_security_center_subscription_pricing` | Set tier to Standard, so that the Defender plan covers this resource type. Standard is billed: ignore this where you leave the plan off on purpose. |
| `cloud_posture_has_extensions` | `azurerm_security_center_subscription_pricing` | Add an extension block for each capability you want in the CloudPosture plan, such as AgentlessVmScanning or SensitiveDataDiscovery. An extension that is not listed stays off. |
| `contact_gets_alerts` | `azurerm_security_center_contact` | Set `alert_notifications` to true, so that the security contact is told about alerts. |
| `admins_get_alerts` | `azurerm_security_center_contact` | Set `alerts_to_admins` to true, so that the subscription's administrators are told about alerts as well. Ignore this if alerts go to a security team that passes them on. |
| `storage_override_declared` | `azurerm_security_center_storage_defender` | Set `override_subscription_settings_enabled` to true, so that the scanning turned on here is not overruled by the subscription's own Defender for Storage settings. |

They warn and never stop a run, and the module works the same without them. To use them, copy the
folder at a release tag into the repository behind your policy set, and raise `enforcement_level` on
the ones that should stop a run. They need Terraform 1.17 or later. `just policy` checks them with
[`tfpolicy`](https://developer.hashicorp.com/terraform/policy/install), and the
[Terraform policy standards](https://libredevops.org/docs/documents/terraform-policy-standards) say how
they are written.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-azure` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just plan`, `just apply`, `just destroy`, `just e2e`, `just test`, `just policy` (the Terraform
policies and their tests; needs tfpolicy), and `just docs` (the plan/apply/destroy recipes mirror
the action, including the storage firewall dance; `just e2e` applies an example then always
destroys it, defaulting to `minimal`, so nothing is left running). `just apply` and `just e2e`
refuse to run unless `DEFENDER_ACCEPT_BILLING=yes` is set: Defender settings are subscription wide,
a Standard plan bills for every resource of its type, and a Free entry turns that plan off for
everyone. CI runs the offline gates only. Releasing is also `just`:
`just increment-release [patch|minor|major]` bumps, tags, and publishes a GitHub release, and the
Terraform Registry picks up the tag.

The test suite is plan-time and offline: `terraform init -backend=false && terraform test` needs no
credentials. One run applies rather than plans, because the assessment definition id it asserts on
is computed and therefore unknowable at plan time; the provider is mocked, so that apply is still
entirely local.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in the table
below so the reason is auditable.

| Trivy ID | Resource | Finding | Justification |
|----------|----------|---------|---------------|
| _None_   |          |         |               |

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here. Where the finding is out of this module's
scope, point the justification at the Libre DevOps module that does address it (for example the
private-endpoint module). Both the file and this table are reviewed in the pull request.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_azurerm"></a> [azurerm](#requirement\_azurerm) | >= 5.0.0, < 6.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_azurerm"></a> [azurerm](#provider\_azurerm) | >= 5.0.0, < 6.0.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [azurerm_security_center_assessment.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/security_center_assessment) | resource |
| [azurerm_security_center_assessment_policy.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/security_center_assessment_policy) | resource |
| [azurerm_security_center_automation.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/security_center_automation) | resource |
| [azurerm_security_center_contact.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/security_center_contact) | resource |
| [azurerm_security_center_server_vulnerability_assessments_setting.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/security_center_server_vulnerability_assessments_setting) | resource |
| [azurerm_security_center_setting.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/security_center_setting) | resource |
| [azurerm_security_center_storage_defender.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/security_center_storage_defender) | resource |
| [azurerm_security_center_subscription_pricing.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/security_center_subscription_pricing) | resource |
| [azurerm_security_center_workspace.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/security_center_workspace) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_assessment_policies"></a> [assessment\_policies](#input\_assessment\_policies) | Custom assessment definitions, keyed by a caller chosen key. An assessment policy is the<br/>DEFINITION of a control: what it checks, how bad it is, and how to fix it. It puts your own<br/>controls into the same posture surface as the Microsoft ones.<br/><br/>A definition on its own reports nothing. Pair it with an entry in var.assessments, which is what<br/>records a result against a specific resource. | <pre>map(object({<br/>    display_name = string<br/>    description  = string<br/><br/>    severity                = optional(string, "Medium")<br/>    categories              = optional(set(string))<br/>    threats                 = optional(set(string))<br/>    implementation_effort   = optional(string)<br/>    user_impact             = optional(string)<br/>    remediation_description = optional(string)<br/>  }))</pre> | `{}` | no |
| <a name="input_assessments"></a> [assessments](#input\_assessments) | Assessment results, keyed by a caller chosen key. An assessment records the outcome of a control<br/>against one target resource.<br/><br/>Name the definition with policy\_key to use a policy this module created, which is what wires the<br/>dependency correctly; or with assessment\_policy\_id to point at a definition that already exists.<br/>Exactly one of the two is required.<br/><br/>status code is Healthy, Unhealthy or NotApplicable. Anything other than Healthy should carry a<br/>cause and description, because that text is what an operator reads in the portal and it is the<br/>only explanation they get. | <pre>map(object({<br/>    target_resource_id = string<br/><br/>    policy_key           = optional(string)<br/>    assessment_policy_id = optional(string)<br/><br/>    status = object({<br/>      code        = string<br/>      cause       = optional(string)<br/>      description = optional(string)<br/>    })<br/><br/>    additional_data = optional(map(string))<br/>  }))</pre> | `{}` | no |
| <a name="input_automations"></a> [automations](#input\_automations) | Workflow automations (the portal calls this Continuous Export), keyed by automation name. This<br/>is the Defender for Cloud equivalent of a Sentinel automation rule: it matches findings and<br/>sends them somewhere.<br/><br/>A source names the kind of data that triggers the automation. Its rule\_sets filter that data:<br/>rules WITHIN a rule set are ANDed, and separate rule sets are ORed. A source with no rule sets<br/>matches everything of that kind, which is usually what you want for an export and rarely what<br/>you want for a Logic App.<br/><br/>An action names where the data goes. Workspace and EventHub are exports; LogicApp is the one<br/>that runs something. A LogicApp action needs trigger\_url and an EventHub action needs<br/>connection\_string, both of which are secrets, so pass them from a data source or key vault<br/>rather than a literal.<br/><br/>For the automation to appear in the portal under Continuous Export, at least one action must be<br/>a Workspace or EventHub export. | <pre>map(object({<br/>    resource_group_name = string<br/>    location            = string<br/>    tags                = optional(map(string))<br/><br/>    description = optional(string)<br/>    enabled     = optional(bool, true)<br/>    scopes      = list(string)<br/><br/>    actions = list(object({<br/>      resource_id       = string<br/>      type              = optional(string)<br/>      connection_string = optional(string)<br/>      trigger_url       = optional(string)<br/>    }))<br/><br/>    sources = list(object({<br/>      event_source = string<br/><br/>      rule_sets = optional(list(object({<br/>        rules = list(object({<br/>          property_path  = string<br/>          property_type  = string<br/>          operator       = string<br/>          expected_value = string<br/>        }))<br/>      })), [])<br/>    }))<br/>  }))</pre> | `{}` | no |
| <a name="input_security_contacts"></a> [security\_contacts](#input\_security\_contacts) | Security contacts, keyed by contact name. These receive Defender for Cloud alert notifications.<br/><br/>A contact is a notification path, not a ticketing path: it emails a human and carries no state.<br/>Where an alert must produce a tracked outcome, wire the alert into a workflow through<br/>var.automations instead, and treat the contact as the human courtesy copy.<br/><br/>Requires Owner on the subscription. | <pre>map(object({<br/>    email = string<br/>    phone = optional(string)<br/><br/>    alert_notifications = optional(bool, true)<br/>    alerts_to_admins    = optional(bool, true)<br/>  }))</pre> | `{}` | no |
| <a name="input_server_vulnerability_assessment_provider"></a> [server\_vulnerability\_assessment\_provider](#input\_server\_vulnerability\_assessment\_provider) | The vulnerability assessment provider for servers, or null to leave the setting unmanaged.<br/>MdeTvm (Defender for Endpoint threat and vulnerability management) is the only supported value<br/>since the retirement of the third party scanners.<br/><br/>Requires Owner on the subscription. Removing this disables the setting. | `string` | `null` | no |
| <a name="input_settings"></a> [settings](#input\_settings) | Defender for Cloud integration toggles, keyed by setting name, with the value being whether the<br/>integration is enabled. These are the switches that decide where Defender for Cloud sends its<br/>findings, so they are the ones that quietly break an estate when they drift.<br/><br/>Sentinel controls bi-directional alert sync with Microsoft Sentinel. MCAS and the WDATP family<br/>control the Defender for Cloud Apps and Defender for Endpoint integrations.<br/><br/>Requires Owner on the subscription. Removing an entry disables that setting rather than leaving<br/>it as it was. | `map(bool)` | `{}` | no |
| <a name="input_storage_defender"></a> [storage\_defender](#input\_storage\_defender) | Per storage account Defender settings, keyed by a caller chosen key. Use this to turn malware<br/>scanning and sensitive data discovery on for a specific account, or to opt one account out of<br/>the subscription default.<br/><br/>override\_subscription\_settings\_enabled is the switch that decides whether this entry is an<br/>override at all. Leave it off and the subscription plan wins.<br/><br/>malware\_scanning\_on\_upload\_cap\_gb\_per\_month caps spend on that account. It is a cap, not a<br/>budget alert: scanning stops for the rest of the month once it is reached, so a low cap silently<br/>stops scanning rather than warning anyone. | <pre>map(object({<br/>    storage_account_id = string<br/><br/>    malware_scanning_on_upload_enabled          = optional(bool)<br/>    malware_scanning_on_upload_cap_gb_per_month = optional(number)<br/>    sensitive_data_discovery_enabled            = optional(bool)<br/>    override_subscription_settings_enabled      = optional(bool)<br/>    scan_results_event_grid_topic_id            = optional(string)<br/>  }))</pre> | `{}` | no |
| <a name="input_subscription_pricing"></a> [subscription\_pricing](#input\_subscription\_pricing) | Microsoft Defender for Cloud plans, keyed by the resource type the plan covers. This is the<br/>coverage lever and the cost lever in one place: moving a type to Standard turns the plan on for<br/>EVERY resource of that type in the subscription and starts billing immediately.<br/><br/>Deleting an entry does not leave the plan as it was; the provider resets that resource type to<br/>Free on destroy, which turns the plan OFF. Removing an entry is therefore a coverage change,<br/>not a no-op.<br/><br/>subplan selects a tier within a plan where one exists (for example DefenderForStorageV2 on<br/>StorageAccounts). Values vary per plan and are not enumerable here, so this module does not<br/>validate them. Changing subplan replaces the resource.<br/><br/>extensions turn individual capabilities on within a plan (for example AgentlessVmScanning or<br/>SensitiveDataDiscovery on CloudPosture). An extension not listed is not enabled. | <pre>map(object({<br/>    tier    = optional(string, "Standard")<br/>    subplan = optional(string)<br/><br/>    extensions = optional(map(object({<br/>      additional_properties = optional(map(string))<br/>    })), {})<br/>  }))</pre> | `{}` | no |
| <a name="input_workspace"></a> [workspace](#input\_workspace) | The Log Analytics workspace Defender for Cloud reports into, or null to leave the setting<br/>unmanaged. scope is the subscription or management group the binding applies to.<br/><br/>Set this when you want Defender for Cloud data landing in your own workspace rather than the<br/>default one, which is the prerequisite for a Sentinel workspace seeing that data through the<br/>Defender for Cloud connector.<br/><br/>Requires Owner on the subscription. | <pre>object({<br/>    scope        = string<br/>    workspace_id = string<br/>  })</pre> | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_assessment_ids"></a> [assessment\_ids](#output\_assessment\_ids) | Map of the caller's key to the assessment id. |
| <a name="output_assessment_policies"></a> [assessment\_policies](#output\_assessment\_policies) | The full custom assessment definition objects, keyed by the caller's key. |
| <a name="output_assessment_policy_ids"></a> [assessment\_policy\_ids](#output\_assessment\_policy\_ids) | Map of the caller's key to the definition id. Pass one of these to another module that records assessments against the same control. |
| <a name="output_assessment_policy_names"></a> [assessment\_policy\_names](#output\_assessment\_policy\_names) | Map of the caller's key to the generated definition name, which Azure allocates rather than accepting from the caller. |
| <a name="output_assessments"></a> [assessments](#output\_assessments) | The full assessment result objects, keyed by the caller's key. |
| <a name="output_automation_ids"></a> [automation\_ids](#output\_automation\_ids) | Map of automation name to its id. Not sensitive, unlike the automation objects themselves, which carry the trigger URLs and connection strings. |
| <a name="output_automations"></a> [automations](#output\_automations) | The full workflow automation objects, keyed by automation name. |
| <a name="output_security_contact_ids"></a> [security\_contact\_ids](#output\_security\_contact\_ids) | Map of contact name to its id. |
| <a name="output_security_contacts"></a> [security\_contacts](#output\_security\_contacts) | The full security contact objects, keyed by contact name. |
| <a name="output_server_vulnerability_assessment"></a> [server\_vulnerability\_assessment](#output\_server\_vulnerability\_assessment) | The server vulnerability assessment setting object, or null when unmanaged. |
| <a name="output_server_vulnerability_assessment_id"></a> [server\_vulnerability\_assessment\_id](#output\_server\_vulnerability\_assessment\_id) | The id of the server vulnerability assessment setting, or null when unmanaged. |
| <a name="output_settings"></a> [settings](#output\_settings) | The full integration toggle objects, keyed by setting name. |
| <a name="output_settings_ids"></a> [settings\_ids](#output\_settings\_ids) | Map of setting name to its id. |
| <a name="output_standard_tier_resource_types"></a> [standard\_tier\_resource\_types](#output\_standard\_tier\_resource\_types) | The resource types currently on the Standard (billable) tier. Useful as the input to a cost report, and as the thing to diff in a pull request when a plan changes. |
| <a name="output_storage_defender"></a> [storage\_defender](#output\_storage\_defender) | The full per storage account Defender objects, keyed by the caller's key. |
| <a name="output_storage_defender_ids"></a> [storage\_defender\_ids](#output\_storage\_defender\_ids) | Map of the caller's key to its id. |
| <a name="output_subscription_pricing"></a> [subscription\_pricing](#output\_subscription\_pricing) | The full Defender plan objects, keyed by resource type. |
| <a name="output_subscription_pricing_ids"></a> [subscription\_pricing\_ids](#output\_subscription\_pricing\_ids) | Map of resource type to the id of its Defender plan. |
| <a name="output_workspace"></a> [workspace](#output\_workspace) | The workspace binding object, or null when the binding is unmanaged. |
| <a name="output_workspace_id"></a> [workspace\_id](#output\_workspace\_id) | The id of the workspace binding, or null when the binding is unmanaged. |
<!-- END_TF_DOCS -->
