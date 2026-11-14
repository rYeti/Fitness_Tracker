using FitTracker.Api.Data;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace FitTracker.Api.Migrations
{
    /// <summary>Stores every email address in lower case (FF-SEC-020), which is how new ones are
    /// written, so the unique index on <c>Users.Email</c> treats <c>Anna@x.de</c> and
    /// <c>anna@x.de</c> as one address.</summary>
    /// <remarks>
    /// Data only: the model and its snapshot are unchanged. An address whose lower-case form
    /// another account already has, or would also get, is left as it is. Lowering it would
    /// break the unique index, fail the migration and, since the API migrates at startup, keep
    /// the API from starting; two such accounts are for the operator to resolve by hand
    /// (docs/security-low-findings-auth.md has the query that lists them).
    /// Written by hand, so it carries its own <c>[Migration]</c> attributes.
    /// </remarks>
    [DbContext(typeof(AppDbContext))]
    [Migration("20261112110000_LowerCaseEmails")]
    public partial class LowerCaseEmails : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.Sql("""
                UPDATE "Users" u SET "Email" = lower(u."Email")
                WHERE u."Email" <> lower(u."Email")
                  AND NOT EXISTS (
                    SELECT 1 FROM "Users" o
                    WHERE o."Id" <> u."Id" AND lower(o."Email") = lower(u."Email"));
                """);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            // The original spellings are not kept.
        }
    }
}
