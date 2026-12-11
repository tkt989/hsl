const std = @import("std");
const zeit = @import("zeit");

pub const HistoryItem = struct {
    time: u64,
    exec_time: u64,
    command: []const u8,

    pub fn deinit(self: HistoryItem, allocator: std.mem.Allocator) void {
        allocator.free(self.command);
    }

    pub fn format(self: HistoryItem, writer: *std.Io.Writer) std.Io.Writer.Error!void {
        try writer.print("HistoryItem{{ .time = {d}, .exec_time = {d}, .command = \"{s}\" }}", .{
            self.time,
            self.exec_time,
            self.command,
        });
    }

    pub fn timeString(self: *const HistoryItem, allocator: std.mem.Allocator, formatString: []const u8, tz: *const zeit.TimeZone) ![]const u8 {
        const instant = zeit.Instant{ .timestamp = @as(i128, self.time) * std.time.ns_per_s, .timezone = tz };
        const dt = instant.time();
        var aw = std.Io.Writer.Allocating.init(allocator);
        defer aw.deinit();

        try dt.strftime(&aw.writer, formatString);
        return aw.toOwnedSlice();
    }
};

test "HistoryItem#timeString UTC" {
    const allocator = std.testing.allocator;
    const item = HistoryItem{ .time = 123, .exec_time = 456, .command = "test" };

    const actual = try item.timeString(allocator, "%Y-%m-%d %H:%M:%S", &zeit.utc);
    defer allocator.free(actual);
    try std.testing.expectEqualStrings("1970-01-01 00:02:03", actual);
}

test "HistoryItem#timeString JST" {
    const allocator = std.testing.allocator;
    const item = HistoryItem{ .time = 123, .exec_time = 456, .command = "test" };

    const tz: zeit.TimeZone = .{
        .fixed = .{
            .name = "JST",
            .offset = 9 * std.time.s_per_hour,
            .is_dst = false,
        },
    };

    const actual = try item.timeString(allocator, "%Y-%m-%d %H:%M:%S", &tz);
    defer allocator.free(actual);
    try std.testing.expectEqualStrings("1970-01-01 09:02:03", actual);
}
