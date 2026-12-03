# DSI web app + Key Vault (managed identity) proof of concept

Terraform that creates a Linux web app and a Key Vault that only managed identities can read, grants the web
app's identity **Key Vault Secrets User** on the vault, and adds an app setting that is a Key Vault reference.
When that setting shows as **Resolved**, the web app has proven it can reach the vault with its identity.
Everything is deployed by a service principal (SPN) with no credentials in the files.

Source material: `discovery.txt` (the ask), `NSA-Organisational Naming Standards` (names),
`NSA-.NET Deployment via GitHub Actions` (per-environment parameter files, plan before apply) and the
DSI infrastructure diagram (West Europe active, North Europe passive, Linux P1v3 prestier plans, Key Vaults
behind private endpoints).

## What gets created (dev, West Europe)

| Resource | Name | Notes |
|---|---|---|
| Resource group | `s141d01-profileservice` | `<prefix>-<app-short-name>` |
| User-assigned identity | `s141d01-signin-profileservice-uami` | name is a guess, not in the standard |
| Key Vault | `s141d01-signin-profileservice-kv` | RBAC only, no access policies |
| Secret | `kv-connection-test` | marker text, not a real secret; value is write-only (not in state) |
| Role assignment | Key Vault Secrets User | web app identity, scoped to the vault |
| Role assignment | Key Vault Secrets Officer | deploying SPN, so it can write the test secret |
| App Service Plan | `s141d01-prestier-g9-asp` | Linux P1v3, as in the diagram |
| Web app | `s141d01-signin-profileservice` | app setting `KV_CONNECTION_TEST = @Microsoft.KeyVault(...)` |
| Private endpoint (optional) | `s141d01-signin-profileservice-kv-pe` | only when `private_networking.enabled = true` |

## Layout

```
terraform/
  versions.tf  providers.tf  variables.tf  main.tf  outputs.tf    root config, wires the modules together
  environments/dev/terraform.tfvars                          one parameter file per environment
  environments/dev/backend.hcl                               state location per environment
  modules/
    naming/                  the naming standard in one place; every other name comes from here
    resource_group/
    user_assigned_identity/
    app_service_plan/
    linux_web_app/           identity, key_vault_reference_identity_id, optional VNet integration
    key_vault/               RBAC only, firewall, purge protection
    key_vault_secret/        write-only value
    role_assignment/
    private_endpoint/
  pipeline-example/terraform-kv-poc.yml   optional GitHub Actions example (OIDC, plan then apply)
```

## How "only managed identity" is enforced

1. `rbac_authorization_enabled = true`, so access policies are ignored. Being Owner or Contributor on the
   subscription gives **no** access to secrets; only a data-plane role on the vault does.
2. The only data-plane roles are the web app's identity (**Secrets User**, read only) and the deploying SPN
   (**Secrets Officer**, needed to write the test secret). Drop the SPN one if secrets will be written another way.
3. `enabled_for_deployment / disk_encryption / template_deployment` are off.
4. With `private_networking.enabled = true` (the target state in the diagram), the vault's public endpoint
   denies everything except `deployer_ip_ranges`, a private endpoint is added, and the web app gets VNet
   integration with all outbound traffic routed through the VNet.

`identity_type` picks the identity:

- `UserAssigned` (default): the identity and its role exist **before** the web app, so the reference resolves on
  first start. `key_vault_reference_identity_id` is set so App Service uses it.
- `SystemAssigned`: the identity is created with the app, so the role is granted after it. Restart the app once
  after the first apply (see below).

## Prerequisites

- Terraform 1.11 or later (write-only attributes), azurerm provider 5.x.
- An SPN (app registration) with:
  - **Contributor** on the subscription (it creates the resource group), or on a pre-created RG if you change that.
  - **Role Based Access Control Administrator** (ideally with a condition limiting it to the Key Vault Secrets
    User/Officer roles) or **User Access Administrator**, on the same scope. Without it the role
    assignments fail with 403.
  - **Storage Blob Data Contributor** on the state container (state auth uses Entra ID, not storage keys).
  - If private networking is on: **Network Contributor** on the shared vnet's RG (subnet join) and
    **Private DNS Zone Contributor** on the `privatelink.vaultcore.azure.net` zone.
- Fill the placeholders in `environments/<env>/backend.hcl`.

## Run plan and apply with the SPN (locally)

```bash
cd terraform

export ARM_TENANT_ID="<tenant-guid>"
export ARM_SUBSCRIPTION_ID="<subscription-guid>"
export ARM_CLIENT_ID="<spn-app-id>"
read -s ARM_CLIENT_SECRET && export ARM_CLIENT_SECRET   # typed, not saved in history or files
# In GitHub Actions use ARM_USE_OIDC=true with a federated credential instead of a secret.

terraform init -backend-config=environments/dev/backend.hcl
terraform fmt -check -recursive
terraform validate
terraform plan -var-file=environments/dev/terraform.tfvars -out=dev.tfplan
# review the plan, then apply exactly that plan:
terraform apply dev.tfplan
```

The apply pauses ~90 seconds (`rbac_propagation_wait`) after the role assignments so the RBAC change reaches
the Key Vault data plane before the secret is written and the app starts. If you still get a 403 writing the
secret, wait a minute and run plan/apply again.

`.terraform.lock.hcl` is not included. Run `terraform init` once and commit the lock file it creates, or
`terraform providers lock -platform=linux_amd64 -platform=windows_amd64 -platform=darwin_arm64`.

## Verify the Key Vault reference resolves

1. **API (quickest):** run the command Terraform prints:

   ```bash
   eval "$(terraform output -raw verify_reference_command)"
   # expected: Resolved
   ```

   Anything else (e.g. `AccessToKeyVaultDenied`, `SecretNotFound`, `VaultNotFound`) comes with a
   `details` field: drop `--query properties.status -o tsv` to see it.

2. **Portal:** web app, Settings, Environment variables. `KV_CONNECTION_TEST` shows *Source: Key vault*
   with a green tick.

3. **Inside the app:** Development Tools, SSH (or `az webapp ssh -g s141d01-profileservice -n s141d01-signin-profileservice`), then
   `echo $KV_CONNECTION_TEST`. It prints `Key Vault reference resolved via managed identity` instead of the
   `@Microsoft.KeyVault(...)` text.

4. **Proof it is identity-only:** as yourself (even with Owner on the subscription),
   `az keyvault secret show --vault-name s141d01-signin-profileservice-kv -n kv-connection-test` returns **Forbidden**,
   because you hold no data-plane role on the vault.

If you used `SystemAssigned`, or the status is not yet Resolved, restart the app to force a refresh:
`az webapp restart -g s141d01-profileservice -n s141d01-signin-profileservice`. App Service otherwise re-checks references
every 24 hours.

## Guesses and open questions

These are marked `GUESS` in the code. Check them before applying.

- **App short name `profileservice`** and **plan group `g9`**: chosen so the PoC cannot collide with the live Profile app
  (`s141d01-signin-pfl` on `prestier-g5`). Switch to `pfl` when baking this into Profile.
- **Key Vault, identity and private endpoint names**: the naming standard does not cover them. I followed the
  diagram's `s141p01-signin-kv` shape: `<prefix>-signin-<app>-kv`, `-uami`, `-kv-pe`.
- **Key Vault name length in North Europe**: `<prefix>-neu-signin-<app>-kv` leaves 2 characters for the app
  name. The plan fails fast if it is too long; a shorter pattern for North Europe needs agreeing.
- **Shared network names** in `private_networking` (vnet RG, PE subnet, DNS zone id) are placeholders. Private
  networking is **off** in dev until they are confirmed. The integration subnet must already exist and
  be delegated to `Microsoft.Web/serverFarms`.
- **Private mode and GitHub-hosted runners**: with the vault private, the SPN reaches it only from
  `deployer_ip_ranges`. The deployment doc already notes private runners are needed long term.
- **.NET 8** stack and **tag keys** (`Environment`, `Product`, `Application`, `ManagedBy`): align with the real
  Profile app and existing DSI tags.
- **Front Door**: not included. This PoC only proves web app to Key Vault access; publishing through Front Door
  (option 3 in the deployment doc) would be a separate change.
- **Production**: no `environments/prod` yet. Add one per the deployment doc (its own tfvars and backend).
