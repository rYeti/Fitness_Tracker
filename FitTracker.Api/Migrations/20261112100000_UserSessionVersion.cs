using FitTracker.Api.Data;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace FitTracker.Api.Migrations
{
    /// <summary><c>Users.SessionVersion</c> (FF-SEC-014): the number an access token must
    /// carry to be accepted. Every account starts at 0, which is also what a token issued
    /// before this column existed reads as, so the deploy signs nobody out.</summary>
    /// <remarks>
    /// Written by hand, so it carries its own <c>[Migration]</c> attributes instead of having a
    /// Designer file; the model snapshot beside it was updated to match.
    /// </remarks>
    [DbContext(typeof(AppDbContext))]
    [Migration("20261112100000_UserSessionVersion")]
    public partial class UserSessionVersion : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<int>(
                name: "SessionVersion",
                table: "Users",
                type: "integer",
                nullable: false,
                defaultValue: 0);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "SessionVersion",
                table: "Users");
        }
    }
}
