using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace FitTracker.Api.Migrations
{
    /// <inheritdoc />
    public partial class AddTrainerNutritionTargets : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<int>(
                name: "TrainerCalorieTarget",
                table: "UserSettings",
                type: "integer",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "TrainerCarbsTargetG",
                table: "UserSettings",
                type: "integer",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "TrainerFatTargetG",
                table: "UserSettings",
                type: "integer",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "TrainerProteinTargetG",
                table: "UserSettings",
                type: "integer",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "TrainerRestCalorieTarget",
                table: "UserSettings",
                type: "integer",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "TrainerRestCarbsTargetG",
                table: "UserSettings",
                type: "integer",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "TrainerRestFatTargetG",
                table: "UserSettings",
                type: "integer",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "TrainerRestProteinTargetG",
                table: "UserSettings",
                type: "integer",
                nullable: true);

            migrationBuilder.AddColumn<Guid>(
                name: "TrainerTargetsSetById",
                table: "UserSettings",
                type: "uuid",
                nullable: true);

            migrationBuilder.AddColumn<Guid>(
                name: "SentByTrainerId",
                table: "MealTemplates",
                type: "uuid",
                nullable: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "TrainerCalorieTarget",
                table: "UserSettings");

            migrationBuilder.DropColumn(
                name: "TrainerCarbsTargetG",
                table: "UserSettings");

            migrationBuilder.DropColumn(
                name: "TrainerFatTargetG",
                table: "UserSettings");

            migrationBuilder.DropColumn(
                name: "TrainerProteinTargetG",
                table: "UserSettings");

            migrationBuilder.DropColumn(
                name: "TrainerRestCalorieTarget",
                table: "UserSettings");

            migrationBuilder.DropColumn(
                name: "TrainerRestCarbsTargetG",
                table: "UserSettings");

            migrationBuilder.DropColumn(
                name: "TrainerRestFatTargetG",
                table: "UserSettings");

            migrationBuilder.DropColumn(
                name: "TrainerRestProteinTargetG",
                table: "UserSettings");

            migrationBuilder.DropColumn(
                name: "TrainerTargetsSetById",
                table: "UserSettings");

            migrationBuilder.DropColumn(
                name: "SentByTrainerId",
                table: "MealTemplates");
        }
    }
}
