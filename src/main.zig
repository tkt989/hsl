const std = @import("std");
const zz = @import("zigzag");
const zeit = @import("zeit");
const Model = @import("model.zig").Model;
const HistoryReader = @import("history_reader.zig").HistoryReader;
const HistoryItem = @import("history_item.zig").HistoryItem;
const RenderOption = @import("render_option.zig").RenderOption;

pub fn main(init: std.process.Init) !void {
    var args = try init.minimal.args.iterateAllocator(init.gpa);
    defer args.deinit();
    _ = args.next();

    const reader = HistoryReader{};
    const result = try reader.readFromPath(init.gpa, init.io, args.next() orelse unreachable);
    defer {
        for (result) |item| {
            item.deinit(init.gpa);
        }
        init.gpa.free(result);
    }

    // std.mem.reverse(HistoryItem, result);

    const tz = try zeit.local(init.gpa, init.io, .{});
    defer tz.deinit();

    var program = zz.Program(Model).initWithModel(init.gpa, init.io, init.environ_map, .{ .data = result, .tz = &tz }, .{});
    defer program.deinit();

    try program.run();
}

test {
    _ = @import("global.zig");
    _ = @import("history_item.zig");
    _ = @import("history_reader.zig");
    _ = @import("model.zig");
    _ = @import("unmetafy.zig");
}
