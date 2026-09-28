using System;
using Microsoft.EntityFrameworkCore.Migrations;
using Npgsql.EntityFrameworkCore.PostgreSQL.Metadata;

#nullable disable

namespace FitTracker.Api.Migrations
{
    /// <inheritdoc />
    public partial class AddAuthThrottleEvents : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "AuthThrottleEvents",
                columns: table => new
                {
                    Id = table.Column<long>(type: "bigint", nullable: false)
                        .Annotation("Npgsql:ValueGenerationStrategy", NpgsqlValueGenerationStrategy.IdentityByDefaultColumn),
                    Kind = table.Column<string>(type: "character varying(32)", maxLength: 32, nullable: false),
                    Key = table.Column<string>(type: "character varying(64)", maxLength: 64, nullable: false),
                    At = table.Column<DateTime>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_AuthThrottleEvents", x => x.Id);
                });

            migrationBuilder.CreateIndex(
                name: "IX_ChatAttachments_UploaderId_CreatedAt",
                table: "ChatAttachments",
                columns: new[] { "UploaderId", "CreatedAt" });

            migrationBuilder.CreateIndex(
                name: "IX_AuthThrottleEvents_At",
                table: "AuthThrottleEvents",
                column: "At");

            migrationBuilder.CreateIndex(
                name: "IX_AuthThrottleEvents_Kind_Key_At",
                table: "AuthThrottleEvents",
                columns: new[] { "Kind", "Key", "At" });
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "AuthThrottleEvents");

            migrationBuilder.DropIndex(
                name: "IX_ChatAttachments_UploaderId_CreatedAt",
                table: "ChatAttachments");
        }
    }
}
