const std = @import("std");
const HistoryItem = @import("history_item.zig").HistoryItem;
const unmetafy = @import("unmetafy.zig").unmetafy;

const State = enum { colon_1, colon_2, semicolon, time, exec_time, command };

const ParserError = error{UnexpectedCharacter};

pub const HistoryReader = struct {
    pub fn readFromPath(self: *const HistoryReader, allocator: std.mem.Allocator, io: std.Io, path: []const u8) ![]HistoryItem {
        const content = try std.Io.Dir.cwd().readFileAlloc(
            io,
            path,
            allocator,
            .unlimited,
        );
        defer allocator.free(content);

        const unmetafied = unmetafy(content);
        return self.readFromContent(allocator, unmetafied);
    }

    pub fn readFromContent(self: *const HistoryReader, allocator: std.mem.Allocator, content: []const u8) ![]HistoryItem {
        const view = try std.unicode.Utf8View.init(content);
        var iter = view.iterator();
        return try self.parse(allocator, &iter);
    }

    fn parse(self: *const HistoryReader, allocator: std.mem.Allocator, iter: *std.unicode.Utf8Iterator) ![]HistoryItem {
        var result: std.ArrayList(HistoryItem) = .empty;
        defer result.deinit(allocator);

        while (iter.i < iter.bytes.len) {
            const item = try self.parseOneline(allocator, iter);
            try result.append(allocator, item);
        }

        return result.toOwnedSlice(allocator);
    }

    fn parseOneline(_: *const HistoryReader, allocator: std.mem.Allocator, iter: *std.unicode.Utf8Iterator) !HistoryItem {
        var result = HistoryItem{ .time = 0, .exec_time = 0, .command = "" };

        var value: std.ArrayList(u8) = .empty;
        defer value.deinit(allocator);

        state: switch (State.colon_1) {
            .colon_1 => {
                if (!std.mem.eql(u8, iter.peek(1), ":")) {
                    return ParserError.UnexpectedCharacter;
                }
                try value.appendSlice(allocator, iter.nextCodepointSlice() orelse "");
                value.clearRetainingCapacity();

                // skip spaces
                while (std.mem.eql(u8, iter.peek(1), " ")) {
                    _ = iter.nextCodepointSlice();
                }
                continue :state .time;
            },
            .colon_2 => {
                if (!std.mem.eql(u8, iter.peek(1), ":")) {
                    return ParserError.UnexpectedCharacter;
                }
                try value.appendSlice(allocator, iter.nextCodepointSlice() orelse "");
                value.clearRetainingCapacity();

                // skip spaces
                while (std.mem.eql(u8, iter.peek(1), " ")) {
                    _ = iter.nextCodepointSlice();
                }
                continue :state .exec_time;
            },

            .semicolon => {
                if (!std.mem.eql(u8, iter.peek(1), ";")) {
                    return ParserError.UnexpectedCharacter;
                }
                try value.appendSlice(allocator, iter.nextCodepointSlice() orelse "");
                value.clearRetainingCapacity();

                // skip spaces
                while (std.mem.eql(u8, iter.peek(1), " ")) {
                    _ = iter.nextCodepointSlice();
                }

                continue :state .command;
            },
            .time => {
                while (isDigit(iter.peek(1))) {
                    try value.appendSlice(allocator, iter.nextCodepointSlice() orelse "");
                }
                result.time = try std.fmt.parseInt(u64, value.items, 10);
                value.clearRetainingCapacity();
                continue :state .colon_2;
            },
            .exec_time => {
                while (isDigit(iter.peek(1))) {
                    try value.appendSlice(allocator, iter.nextCodepointSlice() orelse "");
                }
                result.exec_time = try std.fmt.parseInt(u64, value.items, 10);
                value.clearRetainingCapacity();
                continue :state .semicolon;
            },
            .command => {
                while (iter.i < iter.bytes.len and !(iter.peek(1)[0] == '\n')) {
                    if (std.mem.eql(u8, iter.peek(1), "\\")) {
                        try value.appendSlice(allocator, iter.nextCodepointSlice() orelse "");
                        if (std.mem.eql(u8, iter.peek(1), "\n")) {
                            try value.appendSlice(allocator, iter.nextCodepointSlice() orelse "");
                        }
                        continue;
                    }
                    try value.appendSlice(allocator, iter.nextCodepointSlice() orelse "");
                }
                if (iter.i < iter.bytes.len and iter.peek(1)[0] == '\n') {
                    _ = iter.nextCodepoint();
                }

                result.command = try value.toOwnedSlice(allocator);
                value.clearRetainingCapacity();
            },
        }
        return result;
    }

    fn isDigit(s: []const u8) bool {
        if (s.len == 1 and std.ascii.isDigit(s[0])) {
            return true;
        }
        return false;
    }
};

test "test oneline" {
    const reader = HistoryReader{};
    const result = try reader.readFromContent(std.testing.allocator, ": 1795915510:0;zig version");
    defer std.testing.allocator.free(result);

    for (result) |item| {
        try std.testing.expectEqual(1795915510, item.time);
        try std.testing.expectEqual(0, item.exec_time);
        try std.testing.expectEqualStrings("zig version", item.command);
        defer item.deinit(std.testing.allocator);
    }
}

test "test multiline" {
    const reader = HistoryReader{};
    const content =
        \\: 1795915507:0;exit
        \\: 1795915510:0;zig version
        \\: 1795915512:0;zig build test
    ;

    const expecteds = [_]HistoryItem{
        .{ .time = 1795915507, .exec_time = 0, .command = "exit" },
        .{ .time = 1795915510, .exec_time = 0, .command = "zig version" },
        .{ .time = 1795915512, .exec_time = 0, .command = "zig build test" },
    };

    const result = try reader.readFromContent(std.testing.allocator, content);
    defer std.testing.allocator.free(result);

    for (result, 0..) |item, i| {
        try std.testing.expectEqual(expecteds[i].time, item.time);
        try std.testing.expectEqual(expecteds[i].exec_time, item.exec_time);
        try std.testing.expectEqualStrings(expecteds[i].command, item.command);
        defer item.deinit(std.testing.allocator);
    }
}

test "test multiline escaping" {
    const reader = HistoryReader{};
    const content =
        \\: 1795915507:0;echo "Hello\
        \\World"
        \\: 1795915510:0;zig version
        \\: 1795915512:0;echo "こんにちは\ \
        \\\
        \\世\
        \\界"
    ;

    const expecteds = [_]HistoryItem{
        .{ .time = 1795915507, .exec_time = 0, .command = "echo \"Hello\\\nWorld\"" },
        .{ .time = 1795915510, .exec_time = 0, .command = "zig version" },
        .{ .time = 1795915512, .exec_time = 0, .command = "echo \"こんにちは\\ \\\n\\\n世\\\n界\"" },
    };

    const result = try reader.readFromContent(std.testing.allocator, content);
    defer std.testing.allocator.free(result);

    for (result, 0..) |item, i| {
        try std.testing.expectEqual(expecteds[i].time, item.time);
        try std.testing.expectEqual(expecteds[i].exec_time, item.exec_time);
        try std.testing.expectEqualStrings(expecteds[i].command, item.command);
        defer item.deinit(std.testing.allocator);
    }
}
