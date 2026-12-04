# Profile Service pipeline: reusable workflows

The workflows live in `.github/workflows` and the step templates in `.github/templates` at the repo root.
TFLint and Checkov read `terraform/deployment/.tflint.hcl` and `.checkov.yaml` (azurerm rules, skips with reasons).

| File | What it does |
|---|---|
| `.github/workflows/terraform-profile-service-deployment.yml` | The pipeline. Triggers, which branches apply, and the values for this stack. |
| `.github/workflows/reusable-terraform-quality.yml` | fmt -check, validate, TFLint, Checkov. No Azure access. |
| `.github/workflows/reusable-terraform-plan.yml` | OIDC login, `plan -out`, before/after what-if in the run summary (and PR comment), plan saved as an artifact. |
| `.github/workflows/reusable-terraform-apply.yml` | Approval gate (`approval-environment`), then applies exactly the saved plan (checksum checked). Optionally commits state to the branch. |
| `.github/templates/terraform-*/action.yml` | Shared steps (setup/init, quality, plan, apply, state) used inside the reusable workflows. |
| `.github/templates/terraform-state/action.yml` | Side-car tasks after apply: show state and outputs, commit state (temporary), upload a state backup. |
| `.github/dependabot.yml` | Weekly PRs to bump the pinned actions and providers. |

Reusable workflows have to sit directly in `.github/workflows` (GitHub does not allow sub-folders), hence the `reusable-` prefix.

## Role assignment switch

The apps' role assignments (Key Vault, App Configuration, Service Bus) can be switched off for a run, for
example while the deployment SPN cannot write role assignments. Which value wins, first match:

1. **Run workflow** (manual run): input `enable-role-assignments` = `true` or `false`.
   `tfvars` (the default) skips this step.
2. Variable `ENABLE_ROLE_ASSIGNMENTS` (`true`/`false`) on the deploy GitHub environment, e.g. `dev-deploy`.
3. `enable_role_assignments` in `terraform/environments/<env>/terraform.tfvars`.

The value is passed to `terraform plan` as `-var` and baked into the saved plan, so the apply uses exactly
what was reviewed. The run summary says which value was used. With it off, the plan still deploys the web
apps, identities, Key Vault and App Configuration, and the `pending_role_assignments` output lists the roles
an admin still has to grant.

## Adding another stack or environment

Copy `terraform-profile-service-deployment.yml` and change `stack`, `environment`, `working-directory`,
`var-file`, `deploy-environment`, `approval-environment` and the branch list on the `apply` job.

## One-off setup in GitHub

- Environment `dev-deploy` (exists): variables `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`.
- Environment `dev-approval`: add **required reviewers**. If it does not exist, GitHub creates it on the first run with no reviewers, so apply would not pause.

## State (temporary)

`backend: local` + `state-storage: git` keeps today's behaviour: the state file is committed back to the branch after apply.
Move to remote state as soon as a storage account exists: add `backend "azurerm" {}` to the root module, create
`terraform/environments/dev/backend.hcl`, run `terraform init -migrate-state` once, delete the state files from git,
then in the caller set `backend: azurerm`, `backend-config: ../environments/dev/backend.hcl`, remove `state-storage`
and change the apply job's `contents: write` to `contents: read`.

## Where versions live (one place each)

- Terraform: `DEFAULT_TERRAFORM_VERSION` in `.github/templates/terraform-setup/action.yml` (callers can override with `terraform-version`).
- TFLint and Checkov: the input defaults in `reusable-terraform-quality.yml`.
- Actions: pinned by SHA in the templates and reusable workflows; Dependabot bumps them all in one grouped PR.

## Why side-car tasks are steps, not workflows

Each reusable workflow runs on a fresh runner, so a "push state" workflow could not see the state file the apply
just wrote. Tasks that need the apply's files are composite actions (steps in the same job). Use a separate
reusable workflow only for work that stands alone (e.g. a post-deploy smoke test).
