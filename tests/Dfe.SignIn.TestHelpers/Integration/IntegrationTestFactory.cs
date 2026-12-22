using Microsoft.AspNetCore.Mvc.Testing;

namespace Dfe.SignIn.TestHelpers.Integration;

/// <summary>
/// A reusable base <see cref="WebApplicationFactory{TEntryPoint}"/> for integration tests.
/// Manages SQL container lifecycle, configuration bridging, and database resets.
/// </summary>
/// <typeparam name="TProgram">
/// The entry point class of the API under test (e.g., <c>Program</c>).
/// </typeparam>
public abstract class IntegrationTestFactory<TProgram> : EnvironmentConfiguredWebApplicationFactory<TProgram>
    where TProgram : class
{
    private readonly SqlDatabaseManager _dbManager = new();

    /// <summary>
    /// Defines the database catalogs that this API requires.
    /// Subclasses must override this to declare their catalogs.
    /// </summary>
    protected abstract IReadOnlyList<DatabaseCatalog> DatabaseCatalogs { get; }

    protected IntegrationTestFactory()
    {
        // The container must be started synchronously here because environment variables
        // need to be set before the WebApplicationFactory builds its host in ConfigureWebHost.
        this._dbManager.StartAsync(this.DatabaseCatalogs).GetAwaiter().GetResult();
        this._dbManager.SetConnectionEnvironmentVariables(this.SetEnvironmentVariable);
    }

    /// <summary>
    /// Called after the host has been built and Services are available.
    /// Creates database schemas and initialises Respawners.
    /// This is called automatically by xUnit via <see cref="IAsyncLifetime.InitializeAsync"/>.
    /// </summary>
    public async Task InitialiseDatabasesAsync()
    {
        await this._dbManager.InitialiseSchemasAsync(this.DatabaseCatalogs, this.Services);
    }

    /// <summary>
    /// Resets all databases to their empty schema state via Respawn.
    /// Call from [TestInitialize] or equivalent.
    /// </summary>
    public async Task ResetDatabasesAsync()
    {
        await this._dbManager.ResetAllAsync();
    }

    public override async ValueTask DisposeAsync()
    {
        try {
            await this._dbManager.DisposeAsync();
        }
        finally {
            await base.DisposeAsync();
        }
    }
}
