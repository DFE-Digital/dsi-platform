using System.Net;
using Dfe.SignIn.InternalApi.Client;
using Dfe.SignIn.Web.Profile.Configuration;
using Dfe.SignIn.Web.Profile.HealthChecks;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Diagnostics.HealthChecks;
using Microsoft.Extensions.Options;
using Moq;

namespace Dfe.SignIn.Web.Profile.UnitTests.HealthChecks;

[TestClass]
public sealed class InternalApiHealthCheckTests
{
    private sealed class StubHandler(Func<HttpRequestMessage, HttpResponseMessage> respond) : HttpMessageHandler
    {
        public HttpRequestMessage? Request { get; private set; }

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            this.Request = request;
            return Task.FromResult(respond(request));
        }
    }

    private static HealthCheckContext CreateContext() => new() {
        Registration = new HealthCheckRegistration(
            "internal-api", _ => null!, HealthStatus.Unhealthy, null),
    };

    private static InternalApiHealthCheck CreateCheck(StubHandler handler)
    {
        var factory = new Mock<IHttpClientFactory>();
        factory.Setup(f => f.CreateClient(InternalApiHealthCheck.HttpClientName))
            .Returns(() => new HttpClient(handler) { BaseAddress = new Uri("https://internal.test") });
        return new InternalApiHealthCheck(factory.Object);
    }

    [TestMethod]
    public async Task CheckHealthAsync_Success_ReturnsHealthy_AndCallsPingOnly()
    {
        var handler = new StubHandler(_ => new HttpResponseMessage(HttpStatusCode.OK));

        var result = await CreateCheck(handler).CheckHealthAsync(CreateContext());

        Assert.AreEqual(HealthStatus.Healthy, result.Status);
        Assert.AreEqual("/v2/healthcheck/ping", handler.Request!.RequestUri!.AbsolutePath);
    }

    [TestMethod]
    public async Task CheckHealthAsync_NonSuccess_ReturnsUnhealthy()
    {
        var handler = new StubHandler(_ => new HttpResponseMessage(HttpStatusCode.ServiceUnavailable));

        var result = await CreateCheck(handler).CheckHealthAsync(CreateContext());

        Assert.AreEqual(HealthStatus.Unhealthy, result.Status);
    }

    [TestMethod]
    public async Task CheckHealthAsync_Redirect_ReturnsUnhealthy()
    {
        var handler = new StubHandler(_ => new HttpResponseMessage(HttpStatusCode.Redirect));

        var result = await CreateCheck(handler).CheckHealthAsync(CreateContext());

        Assert.AreEqual(HealthStatus.Unhealthy, result.Status);
    }

    [TestMethod]
    public void AddInternalApiHealthCheck_ConfiguresClientHandlerWithoutRedirects()
    {
        var services = new ServiceCollection();
        services.AddSingleton<IOptions<InternalApiClientOptions>>(new InternalApiClientOptions {
            BaseAddress = new Uri("https://internal.test"),
        });
        services.AddInternalApiHealthCheck();
        using var provider = services.BuildServiceProvider();

        HttpMessageHandler? handler = provider.GetRequiredService<IHttpMessageHandlerFactory>()
            .CreateHandler(InternalApiHealthCheck.HttpClientName);
        while (handler is DelegatingHandler delegating) {
            handler = delegating.InnerHandler;
        }

        Assert.IsInstanceOfType<HttpClientHandler>(handler);
        Assert.IsFalse(((HttpClientHandler)handler!).AllowAutoRedirect);
    }

    [TestMethod]
    public async Task CheckHealthAsync_ConnectionFailure_ReturnsUnhealthy()
    {
        var handler = new StubHandler(_ => throw new HttpRequestException("boom"));

        var result = await CreateCheck(handler).CheckHealthAsync(CreateContext());

        Assert.AreEqual(HealthStatus.Unhealthy, result.Status);
    }
}
