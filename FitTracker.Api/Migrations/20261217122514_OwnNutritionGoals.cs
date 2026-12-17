using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace FitTracker.Api.Migrations
{
    /// <inheritdoc />
    public partial class OwnNutritionGoals : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<int>(
                name: "CarbsGoalG",
                table: "UserSettings",
                type: "integer",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "FatGoalG",
                table: "UserSettings",
                type: "integer",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "ProteinGoalG",
                table: "UserSettings",
                type: "integer",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "RestDayCalorieGoal",
                table: "UserSettings",
                type: "integer",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "RestDayCarbsGoalG",
                table: "UserSettings",
                type: "integer",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "RestDayFatGoalG",
                table: "UserSettings",
                type: "integer",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "RestDayProteinGoalG",
                table: "UserSettings",
                type: "integer",
                nullable: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "CarbsGoalG",
                table: "UserSettings");

            migrationBuilder.DropColumn(
                name: "FatGoalG",
                table: "UserSettings");

            migrationBuilder.DropColumn(
                name: "ProteinGoalG",
                table: "UserSettings");

            migrationBuilder.DropColumn(
                name: "RestDayCalorieGoal",
                table: "UserSettings");

            migrationBuilder.DropColumn(
                name: "RestDayCarbsGoalG",
                table: "UserSettings");

            migrationBuilder.DropColumn(
                name: "RestDayFatGoalG",
                table: "UserSettings");

            migrationBuilder.DropColumn(
                name: "RestDayProteinGoalG",
                table: "UserSettings");
        }
    }
}
