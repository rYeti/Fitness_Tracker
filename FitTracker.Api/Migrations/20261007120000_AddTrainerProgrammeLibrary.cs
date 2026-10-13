using System;
using System.Collections.Generic;
using FitTracker.Api.Data;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace FitTracker.Api.Migrations
{
    /// <summary>A trainer's programme library: <c>WorkoutPlanTemplates</c> gains an owner and
    /// timestamps, and two child tables hold each programme's days and their exercises.</summary>
    /// <remarks>
    /// Written by hand, so it carries its own <c>[Migration]</c> attributes instead of having a
    /// Designer file; the model snapshot beside it was updated to match. Regenerate with
    /// <c>dotnet ef migrations add</c> if you want the Designer, and check that
    /// <c>dotnet ef migrations has-pending-model-changes</c> reports nothing.
    /// </remarks>
    [DbContext(typeof(AppDbContext))]
    [Migration("20261007120000_AddTrainerProgrammeLibrary")]
    public partial class AddTrainerProgrammeLibrary : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<Guid>(
                name: "TrainerId",
                table: "WorkoutPlanTemplates",
                type: "uuid",
                nullable: true);

            migrationBuilder.AddColumn<DateTime>(
                name: "CreatedAt",
                table: "WorkoutPlanTemplates",
                type: "timestamp with time zone",
                nullable: false,
                defaultValue: new DateTime(1, 1, 1, 0, 0, 0, 0, DateTimeKind.Utc));

            migrationBuilder.AddColumn<DateTime>(
                name: "UpdatedAt",
                table: "WorkoutPlanTemplates",
                type: "timestamp with time zone",
                nullable: false,
                defaultValue: new DateTime(1, 1, 1, 0, 0, 0, 0, DateTimeKind.Utc));

            migrationBuilder.CreateTable(
                name: "WorkoutPlanTemplateDays",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    TemplateId = table.Column<Guid>(type: "uuid", nullable: false),
                    Position = table.Column<int>(type: "integer", nullable: false),
                    Name = table.Column<string>(type: "text", nullable: false),
                    Description = table.Column<string>(type: "text", nullable: true),
                    Difficulty = table.Column<int>(type: "integer", nullable: false),
                    EstimatedDurationMinutes = table.Column<int>(type: "integer", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_WorkoutPlanTemplateDays", x => x.Id);
                    table.ForeignKey(
                        name: "FK_WorkoutPlanTemplateDays_WorkoutPlanTemplates_TemplateId",
                        column: x => x.TemplateId,
                        principalTable: "WorkoutPlanTemplates",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "WorkoutPlanTemplateExercises",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    DayId = table.Column<Guid>(type: "uuid", nullable: false),
                    Position = table.Column<int>(type: "integer", nullable: false),
                    ExerciseId = table.Column<Guid>(type: "uuid", nullable: false),
                    Notes = table.Column<string>(type: "text", nullable: true),
                    SupersetGroupId = table.Column<int>(type: "integer", nullable: true),
                    TargetReps = table.Column<List<string>>(type: "text[]", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_WorkoutPlanTemplateExercises", x => x.Id);
                    table.ForeignKey(
                        name: "FK_WorkoutPlanTemplateExercises_WorkoutPlanTemplateDays_DayId",
                        column: x => x.DayId,
                        principalTable: "WorkoutPlanTemplateDays",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateIndex(
                name: "IX_WorkoutPlanTemplates_TrainerId",
                table: "WorkoutPlanTemplates",
                column: "TrainerId");

            migrationBuilder.CreateIndex(
                name: "IX_WorkoutPlanTemplateDays_TemplateId",
                table: "WorkoutPlanTemplateDays",
                column: "TemplateId");

            migrationBuilder.CreateIndex(
                name: "IX_WorkoutPlanTemplateExercises_DayId",
                table: "WorkoutPlanTemplateExercises",
                column: "DayId");

            // Added after the column and its index so existing rows (built-in templates, if
            // any were ever inserted by hand) are valid: they have no trainer.
            migrationBuilder.AddForeignKey(
                name: "FK_WorkoutPlanTemplates_Users_TrainerId",
                table: "WorkoutPlanTemplates",
                column: "TrainerId",
                principalTable: "Users",
                principalColumn: "Id",
                onDelete: ReferentialAction.Cascade);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropForeignKey(
                name: "FK_WorkoutPlanTemplates_Users_TrainerId",
                table: "WorkoutPlanTemplates");

            migrationBuilder.DropTable(
                name: "WorkoutPlanTemplateExercises");

            migrationBuilder.DropTable(
                name: "WorkoutPlanTemplateDays");

            migrationBuilder.DropIndex(
                name: "IX_WorkoutPlanTemplates_TrainerId",
                table: "WorkoutPlanTemplates");

            migrationBuilder.DropColumn(
                name: "TrainerId",
                table: "WorkoutPlanTemplates");

            migrationBuilder.DropColumn(
                name: "CreatedAt",
                table: "WorkoutPlanTemplates");

            migrationBuilder.DropColumn(
                name: "UpdatedAt",
                table: "WorkoutPlanTemplates");
        }
    }
}
