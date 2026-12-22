using System.Net;
using Dfe.SignIn.Base.Framework;
using Dfe.SignIn.InternalApi.Client;
using Dfe.SignIn.Web.Profile.HealthChecks;
using Dfe.SignIn.WebFramework.Configuration;
using Microsoft.Extensions.Diagnostics.HealthChecks;
using Microsoft.Extensions.Options;

namespace Dfe.SignIn.Web.Profile.Configuration;

/// <summary>
/// Extension methods for setting up the internal API health check.
/// </summary>
public static class InternalApiHealthCheckExtensions
{
    /// <summary>
    /// The name of the internal API health check.
    /// </summary>
    public const string HealthCheckName = "internal-api";

    private static readonly TimeSpan HealthCheckTimeout = TimeSpan.FromSeconds(5);

    /// <summary>
    /// Adds a health check that verifies that the internal API is reachable.
    /// </summary>
    /// <remarks>
    ///   <para>Ensure that service collection is configured with <see cref="InternalApiClientOptions"/>.</para>
    /// </remarks>
    /// <param name="services">The collection to add services to.</param>
    /// <returns>
    ///   <para>The service collection instance for chaining.</para>
    /// </returns>
    /// <exception cref="ArgumentException">
    ///   <para>If <paramref name="services"/> is null.</para>
    /// </exception>
    public static IServiceCollection AddInternalApiHealthCheck(this IServiceCollection services)
    {
        ExceptionHelpers.ThrowIfArgumentNull(services, nameof(services));

        // A dedicated client is used so that health checks are not delayed by the
        // retries of the standard client and do not require an access token.
        services
            .AddHttpClient(InternalApiHealthCheck.HttpClientName, (provider, client) => {
                var options = provider.GetRequiredService<IOptions<InternalApiClientOptions>>().Value;
                client.BaseAddress = options.BaseAddress;
                client.Timeout = HealthCheckTimeout;
            })
            .ConfigurePrimaryHttpMessageHandler(provider => {
                var options = provider.GetRequiredService<IOptions<InternalApiClientOptions>>().Value;
                bool useProxy = options.UseProxy && options.BaseAddress.Host != "localhost";
                return new HttpClientHandler {
                    AllowAutoRedirect = false,
                    UseProxy = useProxy,
                    Proxy = useProxy ? new WebProxy(options.ProxyUrl) : null,
                };
            });

        services.AddHealthChecks().AddCheck<InternalApiHealthCheck>(
            name: HealthCheckName,
            failureStatus: HealthStatus.Unhealthy,
            tags: [HealthCheckExtensions.ReadyTag, "api"],
            timeout: HealthCheckTimeout
        );

        return services;
    }
}
