# Profile platform in plain English

A short guide for explaining the profile platform to the team: what role assignments are, what the
`enable_role_assignments` switch does, what the web apps are, and what App Configuration is for.
For the full resource list and dev names, see [RESOURCES.md](RESOURCES.md).

---

## 1. Role assignments

### The idea in one sentence

A role assignment is a permission slip: **"this identity can do this job, on this one thing."**

Every role assignment in Azure has three parts:

| Part | Question it answers | Example |
|---|---|---|
| Who (security principal) | Who is getting access? | The internal API's managed identity |
| What (role) | What are they allowed to do? | Key Vault Secrets User (read secrets) |
| Where (scope) | On which resource? | The profile Key Vault `s141d03-signin-prf-kv` |

Nothing in Azure works without one. A web app can exist next to a Key Vault, but until a role
assignment links them, the vault says "no" to every request.

### Who are the "who"s?

Each web app runs as its **own managed identity** (a user-assigned identity, e.g. `s141d03-signin-prfapi-uami`).
Think of it as a staff badge that Azure issues to the app. There is no password to store or rotate; Azure
handles that. Giving each app its own badge means the Profile app can never use the internal API's access,
and the other way round.

### The roles we use, and why

| Role | Given to | On | What it lets the app do | What it does **not** allow |
|---|---|---|---|---|
| **Key Vault Secrets User** | Internal API only | The Key Vault | Read the value of a secret (e.g. a connection string) | List all keys, create, change or delete secrets |
| **App Configuration Data Reader** | Both apps | The App Configuration store | Read settings and feature flags | Change or delete settings |
| **Azure Service Bus Data Sender** | Both apps (to confirm) | The existing Service Bus, or one queue/topic | Put messages on a queue or topic | Read messages, manage the namespace |
| **Azure Service Bus Data Receiver** | Both apps (to confirm) | The existing Service Bus, or one queue/topic | Take messages off a queue or subscription | Send messages, manage the namespace |

All four are **read or send/receive only**. No app can change its own permissions or another app's data.
This is "least privilege": each app gets only what it needs.

### Who creates the role assignments?

The pipeline's deployment service principal (SPN) runs Terraform. To create a role assignment, the SPN
itself needs permission to hand out permissions (`Microsoft.Authorization/roleAssignments/write`). Normally
that comes from the **Role Based Access Control Administrator** role, limited by a condition to just the
four roles above, so the SPN cannot give out anything more powerful such as Owner.

The SPN itself never gets any of the four roles. It builds the vault but cannot read a single secret.

### Why the pipeline was failing

The current dev SPN does not have `roleAssignments/write`. Terraform got as far as the first role
assignment and Azure refused it with a 403, so the whole apply failed, including the web apps that were
waiting for the roles. A new client ID that does have this right is on its way.

### The switch: `enable_role_assignments`

To stop that one missing permission from blocking everything else, role assignments now have an on/off switch.

**Switch on (`true`, the default):** Terraform creates every role assignment, waits about 90 seconds for
Azure to make them live, then creates or updates the web apps. The apps start with all their access in place.

**Switch off (`false`):**

- **Still deployed:** resource group, both managed identities, Key Vault, App Configuration, private
  endpoints, App Service Plan, both web apps, and their app settings.
- **Skipped:** every role assignment, and the 90-second wait (there is nothing to wait for).
- **The SPN does not need** `roleAssignments/write`, so the plan and apply go through.
- **What this means for the apps:** they are running, but every call to Key Vault, App Configuration or
  Service Bus gets "403 Forbidden" until the roles exist. A Key Vault reference in the app settings shows
  as unresolved in the portal. Nothing is broken; the access simply has not been granted yet.
- **What is left to do** is printed by Terraform in the `pending_role_assignments` output: for each role,
  the app, the role name, the scope and the identity's principal ID. An admin can grant those by hand, or
  you can turn the switch back on once the new SPN is in place and re-run the pipeline.

**Turning it back on** only adds the role assignments. Nothing else is recreated.

**Turning it off after Terraform has created roles** will plan to delete them, so do not switch it off
in an environment where the roles already exist unless that is what you want.

### Where the switch is set

| Where | When to use it |
|---|---|
| `terraform/environments/dev/terraform.tfvars` (`enable_role_assignments = false` today) | The normal setting for the environment. Change to `true` when the new client ID is live. |
| Pipeline **Run workflow** button, input `enable-role-assignments` | A one-off run with it on or off, without a commit. |
| GitHub environment variable `ENABLE_ROLE_ASSIGNMENTS` on `dev-deploy` | Flip it for every run in that environment without a code change. |

The run summary in GitHub Actions shows which value was used.

---

## 2. The web apps

There are two web apps, both .NET on Linux, sharing one **App Service Plan** (the plan is the set of
servers they run on; the apps are what runs on it).

| App | Dev name | What it is | Access it gets |
|---|---|---|---|
| **Profile** | `s141d03-signin-prf` | The Profile service | App Configuration, Service Bus |
| **Internal API** | `s141d03-signin-prfapi` | An API used by other DfE Sign-in services, not the public | App Configuration, Service Bus, **and Key Vault** |

What every app gets, whatever the switch says:

- **Its own managed identity**, set in the `AZURE_CLIENT_ID` app setting, so the .NET code
  (`DefaultAzureCredential`) signs in as that identity with no secrets in config.
- **Hardening:** HTTPS only, TLS 1.2 or higher, FTP and basic-auth publishing turned off.
- **App settings that point at its dependencies**, never the secrets themselves:
  - `AppConfiguration__Endpoint`: where the App Configuration store is.
  - `ServiceBus__FullyQualifiedNamespace`: which Service Bus to talk to (signed in with the identity,
    no connection string).
  - Key Vault references like `@Microsoft.KeyVault(VaultName=...;SecretName=...)` (internal API only).
    App Service fetches the secret at start-up using the app's identity. The secret is put in the vault
    by hand, never by Terraform.
- **Private networking** (once `network.enabled = true` with the dev VNet names): all outbound traffic goes
  through the VNet, so the apps reach Key Vault and App Configuration over private endpoints. Both have
  public access switched off, so this is required before the apps can reach them.

Terraform builds the empty apps. The application code is deployed separately by the .NET pipeline.

---

## 3. App Configuration

### What it is

Azure App Configuration is a **central settings store** for both apps. Instead of copying the same
settings into each app's app settings, they live in one place and the apps read them at start-up (and
can refresh them while running).

Dev name: `s141d03-signin-prf-appcs`.

### What goes in it, and what does not

| Goes in App Configuration | Stays in Key Vault |
|---|---|
| URLs of other services, timeouts, page sizes, log levels | Passwords, connection strings, client secrets, certificates |
| **Feature flags** (turn a feature on for dev but not production) | Anything you would not paste into a chat |
| Per-environment values, using labels (e.g. `dev`, `trn`) | |

If a setting really must be a secret, App Configuration can hold a **Key Vault reference** that points at
the secret, so there is still only one copy of it, in the vault.

### How the apps read it

1. The app setting `AppConfiguration__Endpoint` tells the app where the store is.
2. The app signs in with its managed identity (no access keys: they are disabled on the store).
3. The identity's **App Configuration Data Reader** role lets it read, and nothing else.
4. Over the private endpoint, because the store's public access is off.

With the role assignment switch off, step 3 is missing, so the app gets "403 Forbidden" from the store
until the role is granted.

### How it is set up

- Standard tier, access keys disabled (Entra ID sign-in only), public access off.
- Purge protection on, so a deleted store can be recovered and is not lost by accident.
- Terraform creates the empty store. The settings themselves are added by the team (portal, CLI or the
  app pipeline), not by this Terraform, so the SPN never needs data access to it.
