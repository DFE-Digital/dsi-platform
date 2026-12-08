# Health checks

> **Status:** Draft, written as part of DSI-9013 (Profile health checks). Sections marked **(planned)** describe the target design and are not yet implemented. Everything else describes the implemented behaviour.

## Purpose

Health checks let the platform and monitoring tools answer two different questions about each .NET service:

| Question | Kind | Endpoint | Runs dependency checks? |
|---|---|---|---|
| Is the process running and responding? | Liveness | `/v2/healthcheck/ping` | No |
| Can the service do its job right now? | Readiness | `/v2/healthcheck` | Yes |

Each service owns its own endpoints and reports only the dependencies it actually uses. Overall status across services is not computed by the apps; it is provided by Azure Monitor / Application Insights (see [Monitoring](#monitoring)).

## Conventions

- The .NET apps use the `/v2` prefix: `/v2/healthcheck` and `/v2/healthcheck/ping`. Bare `/healthcheck` and `/healthcheck/ping` are the legacy Node paths and have different semantics (see [Differences from the Node apps](#differences-from-the-node-apps)). Do not add bare aliases to .NET apps.
- Status values follow ASP.NET Core: `Healthy`, `Degraded`, `Unhealthy`. The overall status is the worst individual status.
- Readiness returns HTTP `200` for `Healthy` and `Degraded`, and HTTP `503` for `Unhealthy`.
- Health endpoints are mapped before logging enrichment, routing and authentication, so they are anonymous and do not need `AllowAnonymous`.
- Health endpoints are excluded from tracing via `AddServiceDefaults([...])` in each app's `Program.cs`.
- Response bodies must never contain secrets, connection strings or exception details.

## Current implementation

| Item | Location |
|---|---|
| Endpoint and JSON writer | `src/Dfe.SignIn.WebFramework/Configuration/HealthCheckExtensions.cs` (`UseHealthChecks`: `/v2/healthcheck` runs all checks; `/v2/healthcheck/ping` runs only checks tagged `live`, registered first because the readiness path matches by prefix) |
| Redis check | `src/Dfe.SignIn.WebFramework/Configuration/RedisExtensions.cs` (`SetupRedisCacheStore` registers one `redis-<store>` check per store) |
| Service Bus check | `src/Dfe.SignIn.PublicApi/Configuration/ServiceBusIntegrationExtensions.cs` (PublicApi only) |
| Tracing exclusions | `src/Dfe.SignIn.ServiceDefaults/Extensions.cs` |
| Packages | `AspNetCore.HealthChecks.Redis` and `AspNetCore.HealthChecks.AzureServiceBus` in `Directory.Packages.props` |

Apps currently wired with `AddHealthChecks()` and `UseHealthChecks()`: PublicApi, InternalApi, Help, SelectOrganisation and Profile.

Known limitations of the current implementation:

- Only Profile registers a `self` liveness check so far; other apps' ping endpoints return `Healthy` because no `live` checks run, but they do not yet have a `self` check (follow-up).
- No SQL check exists for Entity Framework contexts.
- `totalDuration` in the response can round to `0`, so assertions must treat it as non-negative.

## Response format

`GET /v2/healthcheck` returns JSON:

```json
{
  "status": "Healthy",
  "timestamp": "2026-12-08T08:00:00Z",
  "checks": [
    { "name": "redis-TokenRedisCache", "status": "Healthy", "duration": 3.2 }
  ],
  "totalDuration": 3.4
}
```

The exact field formats are defined by the writer in `HealthCheckExtensions.cs`; that contract must be preserved.

## Profile (DSI-9013)

Profile readiness (`/v2/healthcheck`) reports:

| Check | Source | Failure status |
|---|---|---|
| `redis-TokenRedisCache` | `TokenRedisCache` (Entra token cache) | Unhealthy |
| `internal-api` | InternalApi `/v2/healthcheck/ping` | Unhealthy |

Profile does not use `GeneralRedisCache`, so no check is registered for it.

Profile liveness (`/v2/healthcheck/ping`) runs only the `self` check, tagged `live`.

### InternalApi dependency

- InternalApi is a hard dependency of Profile, so Profile reports a single `internal-api` check (`src/Dfe.SignIn.Web.Profile/HealthChecks/InternalApiHealthCheck.cs`).
- The check calls InternalApi's **ping** endpoint, not its readiness endpoint. This confirms InternalApi is reachable without cascading InternalApi's own dependency failures (its Redis, SQL, Service Bus) into every consumer.
- Profile does not show InternalApi's `checks[]`, servers or downstream dependencies. Those belong to InternalApi's own health endpoint.
- It uses its own unauthenticated `HttpClient` (base address and proxy rule from `InternalApiClientOptions`) with a 5s timeout, not the standard InternalApi client, whose retries would delay the probe.
- Per-instance health (multiple servers behind one address) is handled by the platform load balancer probes and Azure Monitor, not by Profile.

### Redis checks

- Registered by `SetupRedisCacheStore`, one check per cache store, named `redis-<configuration section name>` (falling back to `redis-<cache store key>` when no section is supplied), so the report identifies which store failed. This replaces the single deduplicated `redis` check. Registering the same store twice does not duplicate the check.
- Tagged `ready` and `cache` (readiness only), 5s timeout. Redis being down returns `503` from readiness and leaves ping at `200`.

## Target design for all .NET apps **(planned, follow-up)**

1. Shared entry points in `WebFramework`: `AddPlatformHealthChecks()` and `UsePlatformHealthChecks()` own the routes, writer, `self` liveness check and tracing exclusions, replacing hand-wired `AddHealthChecks()` and `UseHealthChecks()` in each app.
2. Dependency checks live with the project that owns the dependency, so every app gets them by registering the dependency:
   - Redis: per cache store, in `SetupRedisCacheStore`.
   - SQL: per `DbContext`, in the Entity Framework gateway registration.
   - Service Bus: in the Service Bus extension, for apps that publish.
3. Tags describe role, not app: `live`, `ready`, plus a dependency tag such as `cache`, `database`, `messaging` or `api`. Ping runs `live`; readiness runs everything.
4. Use `failureStatus: Degraded` for dependencies the app can partly function without. Use `Unhealthy` when the app is unusable without it (Profile treats Redis and InternalApi as Unhealthy).
5. Services do not check each other's readiness. Dependency health on another service is checked via that service's ping only, to avoid failures rippling into alerts for every service.

## Adding a health check to a service

1. Register the dependency through its shared extension method so its check is added automatically.
2. If a new kind of dependency needs a check, add it next to the code that owns the dependency, with a descriptive instance name, an explicit timeout, a failure status and tags.
3. Ensure the app calls `AddServiceDefaults` with both `/v2/healthcheck` and `/v2/healthcheck/ping` excluded from tracing.
4. Add tests: readiness is `200` when healthy and `503` with a failing check; ping stays `200` and does not invoke dependency checks.

## Testing

- Profile integration tests live in `tests/Dfe.SignIn.Web.Profile.IntegrationTests`, using xUnit and a factory derived from `EnvironmentConfiguredWebApplicationFactory` (in `Dfe.SignIn.TestHelpers`, shared with the InternalApi integration tests) to host the real application.
- Redis runs in a Testcontainers `redis:7-alpine` container with a dynamically assigned port. The production Redis check is not replaced: stopping the container verifies readiness changes from `200` to `503`, while ping remains `200`.
- InternalApi's HTTP handler remains stubbed so its availability can be controlled independently. Requests use HTTPS without authentication or automatic redirects.
- A Docker-compatible runtime must be running to execute these tests: `dotnet test tests/Dfe.SignIn.Web.Profile.IntegrationTests`. Containers are disposed after each test, and configuration environment variables are restored. The test collection disables parallel execution because configuration is process-wide.

## Monitoring

- Each service is monitored independently. Use one Azure Monitor / Application Insights availability test per service against `/v2/healthcheck`; a non-200 response (`503` when Unhealthy) is a failure.
- Use Azure Monitor alert rules for notifications and a dashboard or workbook for the combined view of all services. No aggregator is built into the apps.
- Use `/v2/healthcheck/ping` only for cheap liveness or restart probes. Do not restart instances because a dependency such as Redis is down.
- Monitoring needs network access to each endpoint, including services that are only reachable privately.
- Tracked under DSI-9014.

## Differences from the Node apps

| | Node (`login.dfe.healthcheck`) | .NET |
|---|---|---|
| Path | `/healthcheck`, `/healthcheck/ping` | `/v2/healthcheck`, `/v2/healthcheck/ping` |
| Status values | `up` / `down` | `Healthy` / `Degraded` / `Unhealthy` |
| HTTP status when failing | `200` | `503` |
| Checks | Discovered by scanning config for Redis and Sequelize connection strings | Registered explicitly per dependency |
| Response | `{ status, details[], version }` | `{ status, timestamp, checks[], totalDuration }` |

Monitoring written for the Node format must not be pointed at .NET endpoints without changes.

## Out of scope

- The function app.
- Internal-API-specific and other apps' health check changes, beyond what the shared pattern provides (follow-up).

## Open questions

- Should the shared refactor (Phase 2) be done in the same PR as DSI-9013, or as a follow-up? (Recommended: follow-up. Not yet confirmed.)
- Is InternalApi's `/v2/healthcheck/ping` reachable anonymously from Profile in every environment (it is mapped before authentication in `Program.cs`, but gateway rules may differ)?
- Does InternalApi expose `/v2/healthcheck/ping` once the shared middleware change is in? Verify.
- Should the `internal-api` check cache its result, and for how long?
- Does the `internal-api` check need any package beyond `HttpClient`?
- Should `/v2/healthcheck` be publicly reachable, or restricted to monitoring sources (and how)? Ping can stay open. Decide with DevOps alongside DSI-9014.
- What do the live probes, deployed routing and DSI-9014 monitoring currently call? The current targets for `/v2/healthcheck` are unverified.
- Which other Redis stores, SQL contexts and downstream APIs should fail readiness for InternalApi, PublicApi, Help and SelectOrganisation?
- Should non-critical dependencies (for example Service Bus on PublicApi) be `Degraded` rather than `Unhealthy`?
- How should the function app expose health, given it does not use the ASP.NET middleware? (Deferred.)
- How should the overall cross-service view be built (dashboard or workbook, alert routing)? (DSI-9014.)
