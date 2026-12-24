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
