using Microsoft.Extensions.Diagnostics.HealthChecks;

namespace Dfe.SignIn.Web.Profile.HealthChecks;

/// <summary>
/// A health check that verifies that the internal API is reachable by calling
/// its liveness endpoint.
/// </summary>
/// <remarks>
///   <para>Only the liveness endpoint is called so that failures of the internal
///   API's own dependencies are not reported by this application.</para>
/// </remarks>
/// <param name="httpClientFactory">A factory for creating HTTP clients.</param>
public sealed class InternalApiHealthCheck(IHttpClientFactory httpClientFactory) : IHealthCheck
{
    /// <summary>
    /// The name of the <see cref="HttpClient"/> used by the health check.
    /// </summary>
    public const string HttpClientName = "InternalApiHealthCheck";

    /// <summary>
    /// The path of the internal API liveness endpoint.
    /// </summary>
    public const string PingPath = "/v2/healthcheck/ping";

    /// <inheritdoc/>
    public async Task<HealthCheckResult> CheckHealthAsync(
        HealthCheckContext context,
        CancellationToken cancellationToken = default)
    {
        try {
            using var client = httpClientFactory.CreateClient(HttpClientName);
            using var response = await client.GetAsync(PingPath, cancellationToken);

            return response.IsSuccessStatusCode
                ? HealthCheckResult.Healthy()
                : new HealthCheckResult(
                    context.Registration.FailureStatus,
                    $"The internal API responded with status code {(int)response.StatusCode}.");
        }
        catch (HttpRequestException) {
            return new HealthCheckResult(
                context.Registration.FailureStatus,
                "The internal API could not be reached.");
        }
    }
}
