using Azure.Identity;
using Dfe.SignIn.WebFramework.Extensions;
using Microsoft.Extensions.Configuration.AzureAppConfiguration;

namespace Dfe.SignIn.InternalApi.Configuration;

/// <summary>
/// Extension methods for composing the application's configuration sources.
/// </summary>
public static class ConfigurationSourceExtensions
{
    /// <summary>
    /// Adds the standard configuration sources, in order of increasing precedence:
    /// <list type="number">
    /// <item>User secrets (local environment only).</item>
    /// <item>Environment variables.</item>
    /// <item>Azure App Configuration (only when a connection string
    /// <c>ConnectionStrings:AppConfiguration</c> or endpoint
    /// <c>AzureAppConfiguration:Endpoint</c> is configured).</item>
    /// </list>
    /// When App Configuration is not configured, the existing appsettings, user
    /// secrets and environment variables apply unchanged.
    /// </summary>
    /// <typeparam name="TProgram">A type in the assembly containing the user secrets id.</typeparam>
    /// <param name="builder">The web application builder.</param>
    /// <returns>The web application builder.</returns>
    /// <exception cref="InvalidOperationException">
    /// Thrown when App Configuration is enabled but <c>AppConfiguration:Tag</c> is missing.
    /// </exception>
    public static WebApplicationBuilder AddConfigurationSources<TProgram>(this WebApplicationBuilder builder)
        where TProgram : class
    {
        var configuration = builder.Configuration;

        if (builder.Environment.IsLocal()) {
            configuration.AddUserSecrets<TProgram>();
        }

        configuration.AddEnvironmentVariables();

        var connectionString = configuration.GetConnectionString("AppConfiguration");
        var endpoint = configuration["AzureAppConfiguration:Endpoint"];
        if (string.IsNullOrEmpty(connectionString) && string.IsNullOrEmpty(endpoint)) {
            return builder;
        }

        var tag = configuration["AppConfiguration:Tag"];
        if (string.IsNullOrEmpty(tag)) {
            throw new InvalidOperationException("AppConfiguration Tag missing from configuration.");
        }

        var credential = new DefaultAzureCredential();
        configuration.AddAzureAppConfiguration(options => {
            if (!string.IsNullOrEmpty(connectionString)) {
                options.Connect(connectionString);
            }
            else {
                options.Connect(new Uri(endpoint!), credential);
            }
            options.Select(KeyFilter.Any, tag)
                .ConfigureKeyVault(kv => kv.SetCredential(credential));
        });

        return builder;
    }
}
