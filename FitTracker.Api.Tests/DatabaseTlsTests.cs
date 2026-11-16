using FitTracker.Api.Services;
using Npgsql;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>FF-SEC-029: Npgsql's default SSL mode falls back to plaintext without saying so.</summary>
public class DatabaseTlsTests
{
    private const string Remote = "Host=db.example.com;Database=forge;Username=api;Password=secret";

    [Fact]
    public void A_remote_database_with_no_ssl_mode_gets_require()
    {
        var (connection, allowsPlaintext) = DatabaseTls.Enforce(Remote, isDevelopment: false);

        var settings = new NpgsqlConnectionStringBuilder(connection);
        Assert.Equal(SslMode.Require, settings.SslMode);
        Assert.False(allowsPlaintext);
        // Nothing else changed.
        Assert.Equal("db.example.com", settings.Host);
        Assert.Equal("secret", settings.Password);
    }

    [Theory]
    [InlineData("SSL Mode=VerifyFull", false)]
    [InlineData("SslMode=Require", false)]
    [InlineData("SSL Mode=Prefer", true)]
    [InlineData("sslmode=Disable", true)]
    public void A_mode_the_owner_wrote_is_kept_and_a_weak_one_is_reported(string mode, bool weak)
    {
        var given = $"{Remote};{mode}";

        var (connection, allowsPlaintext) = DatabaseTls.Enforce(given, isDevelopment: false);

        Assert.Equal(given, connection);
        Assert.Equal(weak, allowsPlaintext);
    }

    [Theory]
    [InlineData("Host=localhost;Database=forge")]
    [InlineData("Host=127.0.0.1;Database=forge")]
    [InlineData("Host=/cloudsql/project:region:instance;Database=forge")]
    public void A_database_on_this_machine_is_left_alone(string local)
    {
        Assert.Equal((local, false), DatabaseTls.Enforce(local, isDevelopment: false));
    }

    [Theory]
    [InlineData(Remote)]
    [InlineData(null)]
    [InlineData("")]
    public void Development_and_a_missing_connection_string_are_left_alone(string? given)
    {
        Assert.Equal((given, false), DatabaseTls.Enforce(given, isDevelopment: true));
        if (string.IsNullOrEmpty(given)) Assert.Equal((given, false), DatabaseTls.Enforce(given, isDevelopment: false));
    }
}
