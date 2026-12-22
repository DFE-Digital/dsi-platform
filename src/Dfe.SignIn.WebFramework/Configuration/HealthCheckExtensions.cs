using System.Diagnostics.CodeAnalysis;
using System.Text.Json;
using Dfe.SignIn.Base.Framework;
using Microsoft.AspNetCore.Diagnostics.HealthChecks;
using Microsoft.Extensions.Diagnostics.HealthChecks;

namespace Dfe.SignIn.WebFramework.Configuration;

/// <summary>
/// Extension methods for setting up health checks in web applications.
/// </summary>
/// <remarks>
///   <para>These extensions are suitable for both MVC and minimal API applications.</para>
/// </remarks>
[ExcludeFromCodeCoverage]
public static class HealthCheckExtensions
{
    /// <summary>
    /// The tag of health checks that are executed by the liveness endpoint.
    /// </summary>
    public const string LiveTag = "live";

    /// <summary>
    /// The tag of health checks that verify dependencies of the application.
    /// </summary>
    public const string ReadyTag = "ready";

    /// <summary>
    /// Registers health checks along with the 'self' check that is executed by the
    /// liveness endpoint.
    /// </summary>
    /// <param name="services">The services collection.</param>
    /// <returns>
    ///   <para>The health checks builder for registering further checks.</para>
    /// </returns>
    /// <exception cref="ArgumentException">
    ///   <para>If <paramref name="services"/> is null.</para>
    /// </exception>
    public static IHealthChecksBuilder AddPlatformHealthChecks(this IServiceCollection services)
    {
        ExceptionHelpers.ThrowIfArgumentNull(services, nameof(services));

        return services.AddHealthChecks().AddCheck(
            "self",
            () => HealthCheckResult.Healthy(),
            tags: [LiveTag]
        );
    }

    /// <summary>
    /// Expose the healthcheck via an endpoint.
    /// </summary>
    /// <remarks>
    ///   <para>The endpoint reports on all registered health checks (readiness).</para>
    ///   <para>An additional '{endpoint}/ping' endpoint is exposed (liveness) which only
    ///   executes health checks tagged with <see cref="LiveTag"/>, so it never calls
    ///   dependencies.</para>
    /// </remarks>
    /// <param name="builder">The builder to register the healthchecks on.</param>
    /// <param name="endpoint">The endpoint which healthchecks will be made available, defaulting to '/v2/healthcheck'.</param>
    /// <exception cref="ArgumentException">
    ///   <para>If <paramref name="builder"/> is null.</para>
    /// </exception>
    public static void UseHealthChecks(this IApplicationBuilder builder, string endpoint = "/v2/healthcheck")
    {
        ExceptionHelpers.ThrowIfArgumentNull(builder, nameof(builder));

        // The liveness endpoint must be registered first because the readiness
        // endpoint would otherwise match the path prefix.
        builder.UseHealthChecks($"{endpoint}/ping", new HealthCheckOptions {
            Predicate = registration => registration.Tags.Contains(LiveTag),
            ResponseWriter = WriteResponse,
        });

        builder.UseHealthChecks(endpoint, new HealthCheckOptions {
            Predicate = _ => true,
            ResponseWriter = WriteResponse,
        });
    }

    private static async Task WriteResponse(HttpContext context, HealthReport report)
    {
        var result = JsonSerializer.Serialize(new {
            status = report.Status.ToString(),
            timestamp = DateTime.UtcNow,
            checks = report.Entries.Select(e => new {
                name = e.Key,
                status = e.Value.Status.ToString(),
                duration = e.Value.Duration.TotalMilliseconds,
            }),
            totalDuration = report.TotalDuration.TotalMilliseconds
        });
        context.Response.ContentType = "application/json";
        await context.Response.WriteAsync(result, CancellationToken.None);
    }
}
