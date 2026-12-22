using System.Net;
using Dfe.SignIn.TestHelpers.Integration;
using Dfe.SignIn.Web.Profile.HealthChecks;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Diagnostics.HealthChecks;
using Testcontainers.Redis;

namespace Dfe.SignIn.Web.Profile.IntegrationTests;

/// <summary>
/// Hosts Profile with a Redis container, a stubbed InternalApi HTTP handler and a stubbed audit check.
/// </summary>
internal sealed class ProfileWebApplicationFactory : EnvironmentConfiguredWebApplicationFactory<Program>
{
    private readonly RedisContainer redis = new RedisBuilder("redis:7-alpine").Build();

    public async Task StartRedisAsync()
    {
        await this.redis.StartAsync();
        this.SetEnvironmentVariable("TokenRedisCache__ConnectionString", this.redis.GetConnectionString());
    }

    public Task StopRedisAsync() => this.redis.StopAsync();

    public override async ValueTask DisposeAsync()
    {
        try {
            await this.redis.DisposeAsync();
        }
        finally {
            await base.DisposeAsync();
        }
    }

    public HttpStatusCode InternalApiPingStatusCode { get; set; } = HttpStatusCode.OK;

    public bool AuditAvailable { get; set; } = true;

    public int AuditHealthCheckCalls { get; private set; }

    public List<string> InternalApiRequestPaths { get; } = [];

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        base.ConfigureWebHost(builder);

        builder.ConfigureTestServices(services => {
            services.AddHttpClient(InternalApiHealthCheck.HttpClientName)
                .ConfigurePrimaryHttpMessageHandler(() => new StubHandler(this));
            services.PostConfigure<HealthCheckServiceOptions>(options => {
                var auditCheck = options.Registrations.Single(r => r.Name.StartsWith("servicebus-audit-", StringComparison.Ordinal));
                auditCheck.Factory = _ => new StubAuditHealthCheck(this);
            });
        });
    }

    private sealed class StubAuditHealthCheck(ProfileWebApplicationFactory factory) : IHealthCheck
    {
        public Task<HealthCheckResult> CheckHealthAsync(HealthCheckContext context, CancellationToken cancellationToken = default)
        {
            factory.AuditHealthCheckCalls++;
            return Task.FromResult(factory.AuditAvailable
                ? HealthCheckResult.Healthy()
                : new HealthCheckResult(context.Registration.FailureStatus));
        }
    }

    private sealed class StubHandler(ProfileWebApplicationFactory factory) : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            factory.InternalApiRequestPaths.Add(request.RequestUri!.AbsolutePath);
            return Task.FromResult(new HttpResponseMessage(factory.InternalApiPingStatusCode));
        }
    }
}
