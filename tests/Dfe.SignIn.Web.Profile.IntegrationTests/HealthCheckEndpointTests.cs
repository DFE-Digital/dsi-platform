using System.Net;
using System.Text.Json;
using Assert = Xunit.Assert;
using Microsoft.AspNetCore.Mvc.Testing;

namespace Dfe.SignIn.Web.Profile.IntegrationTests;

[Collection("ProfileIntegrationTestCollection")]
public sealed class HealthCheckEndpointTests : IAsyncLifetime
{
    private readonly ProfileWebApplicationFactory factory = new();

    public Task InitializeAsync() => this.factory.StartRedisAsync();

    public Task DisposeAsync() => this.factory.DisposeAsync().AsTask();

    private HttpClient CreateClient() => this.factory.CreateClient(new WebApplicationFactoryClientOptions {
        BaseAddress = new Uri("https://localhost"),
        AllowAutoRedirect = false,
    });

    [Fact]
    public async Task Readiness_WhenDependenciesHealthy_Returns200_Anonymously()
    {
        using var client = this.CreateClient();
        using var response = await client.GetAsync("/v2/healthcheck");
        string body = await response.Content.ReadAsStringAsync();

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Contains("\"name\":\"self\"", body);
        Assert.Contains("\"name\":\"redis-TokenRedisCache\"", body);
        Assert.Contains("\"name\":\"internal-api\"", body);
        Assert.Equal(["/v2/healthcheck/ping"], this.factory.InternalApiRequestPaths);
    }

    [Fact]
    public async Task Readiness_WhenRedisUnhealthy_Returns503()
    {
        using var client = this.CreateClient();
        using var healthyResponse = await client.GetAsync("/v2/healthcheck");
        Assert.Equal(HttpStatusCode.OK, healthyResponse.StatusCode);
        await this.factory.StopRedisAsync();

        using var response = await client.GetAsync("/v2/healthcheck");

        Assert.Equal(HttpStatusCode.ServiceUnavailable, response.StatusCode);
        using var body = JsonDocument.Parse(await response.Content.ReadAsStringAsync());
        var checks = body.RootElement.GetProperty("checks").EnumerateArray().ToArray();
        Assert.Equal("Unhealthy", checks.Single(c => c.GetProperty("name").GetString() == "redis-TokenRedisCache")
            .GetProperty("status").GetString());
        Assert.Equal("Healthy", checks.Single(c => c.GetProperty("name").GetString() == "internal-api")
            .GetProperty("status").GetString());
    }

    [Fact]
    public async Task Readiness_WhenInternalApiDown_Returns503()
    {
        this.factory.InternalApiPingStatusCode = HttpStatusCode.ServiceUnavailable;

        using var client = this.CreateClient();
        using var response = await client.GetAsync("/v2/healthcheck");

        Assert.Equal(HttpStatusCode.ServiceUnavailable, response.StatusCode);
    }

    [Fact]
    public async Task Readiness_WhenAuditUnavailable_Returns200WithDegradedStatus()
    {
        this.factory.AuditAvailable = false;
        using var client = this.CreateClient();

        using var response = await client.GetAsync("/v2/healthcheck");

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        using var body = JsonDocument.Parse(await response.Content.ReadAsStringAsync());
        Assert.Equal("Degraded", body.RootElement.GetProperty("status").GetString());
        var auditCheck = body.RootElement.GetProperty("checks").EnumerateArray()
            .Single(c => c.GetProperty("name").GetString()!.StartsWith("servicebus-audit-", StringComparison.Ordinal));
        Assert.Equal("Degraded", auditCheck.GetProperty("status").GetString());
        Assert.Equal(1, this.factory.AuditHealthCheckCalls);
    }

    [Fact]
    public async Task Ping_WhenDependenciesUnhealthy_Returns200WithoutCallingDependencies()
    {
        using var client = this.CreateClient();
        await this.factory.StopRedisAsync();
        this.factory.InternalApiPingStatusCode = HttpStatusCode.ServiceUnavailable;
        this.factory.AuditAvailable = false;

        using var response = await client.GetAsync("/v2/healthcheck/ping");
        string body = await response.Content.ReadAsStringAsync();

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Contains("\"name\":\"self\"", body);
        Assert.DoesNotContain("internal-api", body);
        Assert.DoesNotContain("redis", body);
        Assert.DoesNotContain("servicebus-audit-", body);
        Assert.Equal(0, this.factory.AuditHealthCheckCalls);
        Assert.Empty(this.factory.InternalApiRequestPaths);
    }
}
