using System.Net;
using Dfe.SignIn.TestHelpers.Integration;
using Dfe.SignIn.Web.Profile.HealthChecks;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;
using Testcontainers.Redis;

namespace Dfe.SignIn.Web.Profile.IntegrationTests;

/// <summary>
/// Hosts Profile with a Redis container and a stubbed InternalApi HTTP handler.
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

    public List<string> InternalApiRequestPaths { get; } = [];

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        base.ConfigureWebHost(builder);

        builder.ConfigureTestServices(services => {
            services.AddHttpClient(InternalApiHealthCheck.HttpClientName)
                .ConfigurePrimaryHttpMessageHandler(() => new StubHandler(this));
        });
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
