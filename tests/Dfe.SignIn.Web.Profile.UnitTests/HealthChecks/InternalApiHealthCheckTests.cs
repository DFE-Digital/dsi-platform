using System.Net;
using Dfe.SignIn.Web.Profile.HealthChecks;
using Microsoft.Extensions.Diagnostics.HealthChecks;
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
    public async Task CheckHealthAsync_ConnectionFailure_ReturnsUnhealthy()
    {
        var handler = new StubHandler(_ => throw new HttpRequestException("boom"));

        var result = await CreateCheck(handler).CheckHealthAsync(CreateContext());

        Assert.AreEqual(HealthStatus.Unhealthy, result.Status);
    }
}
