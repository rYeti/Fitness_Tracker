using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace FitTracker.Api.Migrations
{
    /// <inheritdoc />
    public partial class NullableWeightGoals : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AlterColumn<double>(
                name: "StartingWeight",
                table: "UserSettings",
                type: "double precision",
                nullable: true,
                oldClrType: typeof(double),
                oldType: "double precision");

            migrationBuilder.AlterColumn<double>(
                name: "GoalWeight",
                table: "UserSettings",
                type: "double precision",
                nullable: true,
                oldClrType: typeof(double),
                oldType: "double precision");

            // The old defaults, untouched: nobody chose them, and the app showed them as
            // the user's own progress. The questionnaire logs the starting weight as a
            // weigh-in, so a real 80 -> 70 has a record of 80 and is kept. The app's
            // schema 51 clears the same rows. See docs/weight-goal-defaults.md.
            migrationBuilder.Sql(
                """
                UPDATE "UserSettings" SET "StartingWeight" = NULL, "GoalWeight" = NULL
                WHERE "StartingWeight" = 80 AND "GoalWeight" = 70
                AND NOT EXISTS (
                    SELECT 1 FROM "WeightTrackings" w
                    WHERE w."UserId" = "UserSettings"."UserId" AND w."Weight" = 80)
                """);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.Sql("""UPDATE "UserSettings" SET "StartingWeight" = 80 WHERE "StartingWeight" IS NULL""");
            migrationBuilder.Sql("""UPDATE "UserSettings" SET "GoalWeight" = 70 WHERE "GoalWeight" IS NULL""");

            migrationBuilder.AlterColumn<double>(
                name: "StartingWeight",
                table: "UserSettings",
                type: "double precision",
                nullable: false,
                defaultValue: 0.0,
                oldClrType: typeof(double),
                oldType: "double precision",
                oldNullable: true);

            migrationBuilder.AlterColumn<double>(
                name: "GoalWeight",
                table: "UserSettings",
                type: "double precision",
                nullable: false,
                defaultValue: 0.0,
                oldClrType: typeof(double),
                oldType: "double precision",
                oldNullable: true);
        }
    }
}
