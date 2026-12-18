using FitTracker.Api.Data;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace FitTracker.Api.Migrations
{
    /// <summary><c>WorkoutSetTemplates.TargetWeight</c>: the weight a plan names for a set, in
    /// kilograms. Nullable with no default — every set planned before it has no target, and
    /// "none" is null, never 0 (docs/planned-set-targets.md).</summary>
    /// <remarks>
    /// Written by hand, so it carries its own <c>[Migration]</c> attributes instead of having a
    /// Designer file; the model snapshot beside it was updated to match.
    /// </remarks>
    [DbContext(typeof(AppDbContext))]
    [Migration("20261218120000_WorkoutSetTemplateTargetWeight")]
    public partial class WorkoutSetTemplateTargetWeight : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<double>(
                name: "TargetWeight",
                table: "WorkoutSetTemplates",
                type: "double precision",
                nullable: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "TargetWeight",
                table: "WorkoutSetTemplates");
        }
    }
}
