using Dfe.SignIn.WebFramework.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Diagnostics.HealthChecks;
using Microsoft.Extensions.Options;

namespace Dfe.SignIn.WebFramework.UnitTests.Configuration;

[TestClass]
public sealed class HealthCheckExtensionsTests
{
    #region AddPlatformHealthChecks(IServiceCollection)

    [TestMethod]
    public void AddPlatformHealthChecks_Throws_WhenServicesArgumentIsNull()
    {
        Assert.ThrowsExactly<ArgumentNullException>(()
            => HealthCheckExtensions.AddPlatformHealthChecks(null!));
    }

    [TestMethod]
    public void AddPlatformHealthChecks_RegistersSelfCheckTaggedAsLive()
    {
        var services = new ServiceCollection();

        services.AddPlatformHealthChecks();

        using var provider = services.BuildServiceProvider();
        var options = provider.GetRequiredService<IOptions<HealthCheckServiceOptions>>().Value;
        var registration = Assert.ContainsSingle(options.Registrations);
        Assert.AreEqual("self", registration.Name);
        CollectionAssert.Contains(registration.Tags.ToList(), HealthCheckExtensions.LiveTag);
    }

    #endregion
}
