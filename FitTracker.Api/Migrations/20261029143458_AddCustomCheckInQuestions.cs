using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace FitTracker.Api.Migrations
{
    /// <inheritdoc />
    public partial class AddCustomCheckInQuestions : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AlterColumn<int>(
                name: "Sleep",
                table: "WeeklyCheckIns",
                type: "integer",
                nullable: true,
                oldClrType: typeof(int),
                oldType: "integer");

            migrationBuilder.AlterColumn<int>(
                name: "Energy",
                table: "WeeklyCheckIns",
                type: "integer",
                nullable: true,
                oldClrType: typeof(int),
                oldType: "integer");

            migrationBuilder.AddColumn<string>(
                name: "AnswersJson",
                table: "WeeklyCheckIns",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "CheckInQuestionsJson",
                table: "TrainerClients",
                type: "text",
                nullable: true);

            migrationBuilder.CreateTable(
                name: "TrainerCheckInForms",
                columns: table => new
                {
                    TrainerId = table.Column<Guid>(type: "uuid", nullable: false),
                    QuestionsJson = table.Column<string>(type: "text", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_TrainerCheckInForms", x => x.TrainerId);
                    table.ForeignKey(
                        name: "FK_TrainerCheckInForms_Users_TrainerId",
                        column: x => x.TrainerId,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                });
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "TrainerCheckInForms");

            migrationBuilder.DropColumn(
                name: "AnswersJson",
                table: "WeeklyCheckIns");

            migrationBuilder.DropColumn(
                name: "CheckInQuestionsJson",
                table: "TrainerClients");

            migrationBuilder.AlterColumn<int>(
                name: "Sleep",
                table: "WeeklyCheckIns",
                type: "integer",
                nullable: false,
                defaultValue: 0,
                oldClrType: typeof(int),
                oldType: "integer",
                oldNullable: true);

            migrationBuilder.AlterColumn<int>(
                name: "Energy",
                table: "WeeklyCheckIns",
                type: "integer",
                nullable: false,
                defaultValue: 0,
                oldClrType: typeof(int),
                oldType: "integer",
                oldNullable: true);
        }
    }
}
