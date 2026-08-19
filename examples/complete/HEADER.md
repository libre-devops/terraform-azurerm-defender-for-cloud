<!--
  Header for the complete example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Complete example

Every supported input exercised, with the supporting workspace and storage account the module needs
to point at, so the whole thing applies and destroys in one run with nothing left behind.

**Cost:** every `subscription_pricing` entry is pinned to the `Free` tier. Standard bills from the
moment it applies and covers every resource of that type in the subscription, so an example that
runs unattended must not enable it. Change `tier` to `Standard` only for a test you are watching,
and destroy it straight afterwards.

**Blast radius:** destroying this example resets each named resource type to `Free`, which turns
that plan off, and disables each named setting. Run it in a subscription where that is acceptable.

Run it with `just e2e complete`, which applies the stack then always destroys it.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
