# Profile platform Terraform

```
terraform/
  deployment/              root module (what the pipeline runs)
    main.tf                resources, wired from modules
    data.tf                lookups of existing resources (Service Bus, VNet, subnets, DNS zones)
    variables.tf           inputs, incl. `apps` (one entry per web app) and `network` (per environment)
    moved.tf               keeps the PoC's web app and identity, drops the test secret from Terraform
    outputs.tf
    tests/                 offline plan tests with mocked Azure: terraform init -backend=false && terraform test
    .tflint.hcl .checkov.yaml .terraform.lock.hcl
  environments/
    dev/terraform.tfvars   s141d03, dev VNet/Service Bus (TODO values)
    trn/terraform.tfvars   sandbox, its own VNet/Service Bus (TODO values)
    */backend.hcl          remote state settings for later
  modules/                 naming, resource_group, user_assigned_identity, key_vault, app_configuration,
                           private_endpoint, role_assignment, app_service_plan, linux_web_app
  RESOURCES.md             what every resource is and why (incl. the role assignment switch)
  EXPLAINER.md             plain-English explainer: role assignments, web apps, App Configuration
  PIPELINE-README.md       the GitHub Actions pipeline (.github/workflows, .github/templates)
```

Pipeline: the caller in `profile-service-pipeline` already points at `terraform/deployment` and
`../environments/dev/terraform.tfvars`. For trn, copy its plan/apply jobs with `environment: trn`,
`var-file: ../environments/trn/terraform.tfvars` and a `trn-deploy` GitHub environment whose federated
credential trusts the SPN. The two environments then need separate state (two state files, or two backend keys).

Role assignments: `enable_role_assignments` (in each tfvars) turns the apps' role assignments on or off.
Off = everything else still deploys, and the `pending_role_assignments` output lists what is still to grant.
Dev is off until the new RBAC-capable client ID is in place; then set it to `true` (or run the pipeline
manually with `enable-role-assignments: true`).

Before the first apply: fill every `TODO` in the environment's tfvars, keep `group_index` at your current
value, and set `network.enabled = true` once the VNet names are confirmed.
