using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.Configuration;

namespace Dfe.SignIn.TestHelpers.Integration;

/// <summary>
/// A <see cref="WebApplicationFactory{TEntryPoint}"/> that bridges a static settings file
/// into process environment variables, restoring them on disposal.
/// </summary>
/// <remarks>
///   <para>Settings are supplied as environment variables because applications that use
///   top-level statements read configuration before the test host is configured.</para>
///   <para>Environment variables are process-wide, so test classes using a derived factory
///   must not run in parallel with each other.</para>
/// </remarks>
/// <typeparam name="TProgram">
/// The entry point class of the application under test (e.g., <c>Program</c>).
/// </typeparam>
public abstract class EnvironmentConfiguredWebApplicationFactory<TProgram> : WebApplicationFactory<TProgram>
    where TProgram : class
{
    private readonly Dictionary<string, string?> _originalEnvironmentValues = new(StringComparer.OrdinalIgnoreCase);

    /// <summary>
    /// The settings file, in the test project's output directory, that is written
    /// to environment variables. Return an empty string to load nothing.
    /// </summary>
    protected virtual string AppSettingsFileName { get; } = "appsettings.Test.json";

    protected EnvironmentConfiguredWebApplicationFactory()
    {
        this.SetEnvironmentVariable("ASPNETCORE_ENVIRONMENT", "Test");

        this.LoadStaticConfigurations(this.AppSettingsFileName);
    }

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        builder.UseEnvironment("Test");
    }

    /// <summary>
    /// Sets an environment variable, remembering its original value so that it
    /// is restored when the factory is disposed.
    /// </summary>
    protected void SetEnvironmentVariable(string key, string? value)
    {
        if (!this._originalEnvironmentValues.ContainsKey(key)) {
            this._originalEnvironmentValues[key] = Environment.GetEnvironmentVariable(key);
        }

        Environment.SetEnvironmentVariable(key, value);
    }

    /// <summary>
    /// Restores all environment variables set through <see cref="SetEnvironmentVariable"/>.
    /// </summary>
    protected void RestoreEnvironmentVariables()
    {
        foreach (var (key, originalValue) in this._originalEnvironmentValues) {
            Environment.SetEnvironmentVariable(key, originalValue);
        }

        this._originalEnvironmentValues.Clear();
    }

    private void LoadStaticConfigurations(string appSettingsFileName)
    {
        if (string.IsNullOrEmpty(appSettingsFileName)) {
            return;
        }

        var config = new ConfigurationBuilder()
            .SetBasePath(AppContext.BaseDirectory)
            .AddJsonFile(appSettingsFileName, optional: false)
            .Build();

        foreach (var pair in config.AsEnumerable()) {
            if (pair.Value is not null) {
                var envKey = pair.Key.Replace(":", "__");
                this.SetEnvironmentVariable(envKey, pair.Value);
            }
        }
    }

    public override async ValueTask DisposeAsync()
    {
        try {
            await base.DisposeAsync();
        }
        finally {
            this.RestoreEnvironmentVariables();
        }
    }
}
