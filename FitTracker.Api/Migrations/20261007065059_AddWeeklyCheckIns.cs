using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace FitTracker.Api.Migrations
{
    /// <inheritdoc />
    public partial class AddWeeklyCheckIns : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<int>(
                name: "CheckInDay",
                table: "TrainerClients",
                type: "integer",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "CheckInMacro",
                table: "TrainerClients",
                type: "character varying(16)",
                maxLength: 16,
                nullable: false,
                defaultValue: "protein");

            migrationBuilder.CreateTable(
                name: "WeeklyCheckIns",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    TrainerId = table.Column<Guid>(type: "uuid", nullable: false),
                    ClientId = table.Column<Guid>(type: "uuid", nullable: false),
                    WeekEnding = table.Column<DateOnly>(type: "date", nullable: false),
                    Energy = table.Column<int>(type: "integer", nullable: false),
                    Sleep = table.Column<int>(type: "integer", nullable: false),
                    Note = table.Column<string>(type: "character varying(1000)", maxLength: 1000, nullable: true),
                    StatsJson = table.Column<string>(type: "text", nullable: false),
                    SubmittedAt = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                    ReviewedAt = table.Column<DateTime>(type: "timestamp with time zone", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_WeeklyCheckIns", x => x.Id);
                    table.ForeignKey(
                        name: "FK_WeeklyCheckIns_Users_ClientId",
                        column: x => x.ClientId,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                    table.ForeignKey(
                        name: "FK_WeeklyCheckIns_Users_TrainerId",
                        column: x => x.TrainerId,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateIndex(
                name: "IX_WeeklyCheckIns_ClientId",
                table: "WeeklyCheckIns",
                column: "ClientId");

            migrationBuilder.CreateIndex(
                name: "IX_WeeklyCheckIns_TrainerId_ClientId_WeekEnding",
                table: "WeeklyCheckIns",
                columns: new[] { "TrainerId", "ClientId", "WeekEnding" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_WeeklyCheckIns_TrainerId_ReviewedAt",
                table: "WeeklyCheckIns",
                columns: new[] { "TrainerId", "ReviewedAt" });
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "WeeklyCheckIns");

            migrationBuilder.DropColumn(
                name: "CheckInDay",
                table: "TrainerClients");

            migrationBuilder.DropColumn(
                name: "CheckInMacro",
                table: "TrainerClients");
        }
    }
}
