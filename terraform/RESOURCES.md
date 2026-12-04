# Profile platform: what each resource is and why it is there

Two web apps (Profile and the internal API) on one App Service Plan. They share a Key Vault and an App
Configuration store, and both talk to an existing Service Bus. Each app signs in to Azure as its **own
user-assigned managed identity**, and each identity gets only the access its entry in `apps` asks for.
No passwords or connection strings are stored in Terraform, in app settings or in state.

Names below are for dev (`s141d03`). trn uses its own prefix and its own VNet, Service Bus and DNS (see
`environments/trn/terraform.tfvars`).

```
                         ┌──────── existing (looked up, not managed) ───────┐
                         │  Service Bus namespace   dev/trn VNet + subnets   │
                         │  privatelink DNS zones (vaultcore, azconfig)      │
                         └──────────────────────────────────────────────────┘
                                 ▲ Data Sender / Receiver           ▲ VNet integration, private endpoints
 ┌──────────── s141d03-prf-rg ──────────────────────────────────────┼──────────────────────────┐
 │  s141d03-prestier-g9-asp ── s141d03-signin-prf      (uami: ...-prf-uami)   ─┐                │
 │                         └── s141d03-signin-prfapi   (uami: ...-prfapi-uami) ─┤ App Config Reader
 │  s141d03-signin-prf-appcs  (App Configuration) ◄─────────────────────────────┘  + private endpoint
 │  s141d03-signin-prf-kv     (Key Vault)          ◄── Secrets User (internal API only) + private endpoint
 └──────────────────────────────────────────────────────────────────────────────────────────────┘
```

## Resources this deployment creates

| Resource | Dev name | Module | What it does in this deployment |
|---|---|---|---|
| Resource group | `s141d03-prf-rg` | `resource_group` | Holds everything below, so the platform can be secured, costed and torn down as one unit. |
| User-assigned identity (Profile) | `s141d03-signin-prf-uami` | `user_assigned_identity` | The identity the Profile app runs as. Created **before** the app so its roles are already in place when the app first starts. |
| User-assigned identity (internal API) | `s141d03-signin-prfapi-uami` | `user_assigned_identity` | Same, for the internal API. Separate identities mean one app's access never leaks to the other. |
| Key Vault | `s141d03-signin-prf-kv` | `key_vault` | Holds the apps' secrets. Built to the Azure Policy guardrails: RBAC only, purge protection on, soft delete, public access off, firewall Deny. **Secrets are added outside Terraform**; Terraform never sees their values. |
| Key Vault private endpoint | `s141d03-signin-prf-kv-pe` | `private_endpoint` | Gives the vault a private IP in the environment's VNet and registers it in `privatelink.vaultcore.azure.net`, so the apps reach it without public access. Created when `network.enabled = true`. |
| App Configuration store | `s141d03-signin-prf-appcs` | `app_configuration` | Central non-secret settings and feature flags for both apps. Access keys are disabled (Entra ID only), public access off, Standard SKU, purge protection on. Keys can point at Key Vault secrets with Key Vault references. |
| App Configuration private endpoint | `s141d03-signin-prf-appcs-pe` | `private_endpoint` | Private IP for the store, registered in `privatelink.azconfig.io`. Created when `network.enabled = true`. |
| Role: Key Vault Secrets User | on the vault | `role_assignment` | Lets an app **read** secret values (no list of keys, no write, no delete). Default: internal API only (`key_vault_access`). |
| Role: App Configuration Data Reader | on the store | `role_assignment` | Lets an app **read** settings. Default: both apps (`app_configuration_access`). |
| Role: Azure Service Bus Data Sender / Receiver | on the namespace, or one queue/topic | `role_assignment` | Lets an app send and/or receive messages on the **existing** Service Bus, per `service_bus_roles`. Scope to `queues/<name>` or `topics/<name>` for least privilege. |
| RBAC propagation wait | (no Azure resource) | `time_sleep` | Waits ~90s after the role assignments so data-plane access is live before the apps start. Skipped when `enable_role_assignments = false`. |
| App Service Plan | `s141d03-prestier-g9-asp` | `app_service_plan` | Linux plan (P1v3) the two apps share. |
| Web app: Profile | `s141d03-signin-prf` | `linux_web_app` | The Profile site. HTTPS only, TLS 1.2+, FTP and basic-auth publishing off, runs as its own identity, VNet-integrated (all outbound through the VNet) when `network.enabled`. |
| Web app: internal API | `s141d03-signin-prfapi` | `linux_web_app` | The internal API, same hardening. The only app with Key Vault access by default. |

The three role rows above and the wait are only created when **`enable_role_assignments = true`**
(see "Role assignment switch" below). Everything else in the table is created either way.

## Role assignment switch (`enable_role_assignments`)

| | Switch on (`true`, the default) | Switch off (`false`) |
|---|---|---|
| Resource group, identities, Key Vault, App Configuration, private endpoints, plan, web apps | Created | Created |
| Role assignments (Key Vault Secrets User, App Configuration Data Reader, Service Bus Sender/Receiver) | Created | **Not created** |
| RBAC propagation wait | Runs | Skipped |
| SPN needs `roleAssignments/write` | Yes | No |
| Apps can read Key Vault, App Configuration, Service Bus | Yes, after the wait | **No**, until the roles are granted |
| Output `pending_role_assignments` | Empty | Lists every role still to grant: app, role, scope, principal id |

Set per environment in `environments/<env>/terraform.tfvars` (dev is `false` until the new client ID arrives),
or per pipeline run (workflow input `enable-role-assignments`, or the `ENABLE_ROLE_ASSIGNMENTS` variable on the
deploy environment). Turning it back on later just adds the role assignments; nothing is recreated.
Turning it **off** after Terraform has created roles plans their deletion, which also needs
`roleAssignments/delete`. See `EXPLAINER.md` for the plain-English version.

## Existing resources it only reads (data sources in `deployment/data.tf`)

| Resource | Why it is needed |
|---|---|
| Service Bus namespace (`service_bus`) | Gives the role assignments their scope and the apps the namespace host name. Not created or changed. |
| Environment VNet, private endpoint subnet, app integration subnet (`network`) | Each environment (dev, trn) has its **own** VNet; only the names in its tfvars change. The integration subnet must be delegated to `Microsoft.Web/serverFarms`. |
| Private DNS zones `privatelink.vaultcore.azure.net`, `privatelink.azconfig.io` | Private endpoints register their IPs here so the apps resolve the vault and store to private addresses. |
| Current client config | Tenant id for the Key Vault. |

## App settings each app gets

| Setting | Value | Used for |
|---|---|---|
| `AZURE_CLIENT_ID` | the app's own identity client id | Makes `DefaultAzureCredential` use the app's user-assigned identity. |
| `AppConfiguration__Endpoint` | `https://<store>.azconfig.io` | Apps with `app_configuration_access`. |
| `ServiceBus__FullyQualifiedNamespace` | `<namespace>.servicebus.windows.net` | Apps with Service Bus roles. Connect with the identity, not a connection string. |
| Each entry in `key_vault_references` | `@Microsoft.KeyVault(VaultName=...;SecretName=...)` | App Service resolves it with the app's identity at start-up. Apps with `key_vault_access` only. |
| `app_settings` | as given | Anything else, non-secret. |

## What the deployment SPN needs (the new client id)

The SPN only uses the control plane. It never reads secrets, settings or messages.

| Role | Scope | Why |
|---|---|---|
| Contributor | the platform resource group (or subscription, to create the group) | Create and update the resources above. |
| Role Based Access Control Administrator, **conditioned** to: Key Vault Secrets User, App Configuration Data Reader, Azure Service Bus Data Sender, Azure Service Bus Data Receiver | the platform resource group **and** the Service Bus namespace (or its resource group) | Create the apps' role assignments, and nothing more powerful. |
| Reader | Service Bus resource group, network resource group, DNS zone resource group | Look up the existing resources. |
| Network Contributor (or a custom role with `subnets/join/action`) | the environment's VNet | Join the app integration and private endpoint subnets. |
| Private DNS Zone Contributor | the privatelink DNS zones | Register the private endpoints' records. |
| Storage Blob Data Contributor | the state container | Once state moves to the azurerm backend. |

## Moving from the single-app PoC

`deployment/moved.tf` keeps what is already deployed in dev: the existing web app and identity become the
`profile` entries (no recreate), and the old test secret is dropped from Terraform without deleting it.
The PoC's Key Vault role for the Profile identity is removed (Profile no longer has Key Vault access by
default; set `key_vault_access = true` on `profile` if it needs it).
