# Minimal call: a single security contact.
#
# Every input to this module is optional, so the smallest valid call is any one of them. A contact
# is the one chosen here deliberately: it is subscription scoped but purely additive, it costs
# nothing, and destroying it leaves the subscription exactly as it was found.
#
# The pricing plans are NOT exercised here on purpose. Moving a resource type to Standard bills
# from the moment it applies, and removing an entry later resets that type to Free, which turns the
# plan off. Neither belongs in an example that runs unattended in CI.
module "this" {
  source = "../../"

  security_contacts = {
    soc = {
      email = "soc@example.com"
    }
  }
}
