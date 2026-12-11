//! ZigZag Counter Example
//! Demonstrates state management with a simple counter.
const std = @import("std");
const zz = @import("zigzag");
const zeit = @import("zeit");
const HistoryReader = @import("history_reader.zig").HistoryReader;
const HistoryItem = @import("history_item.zig").HistoryItem;
const RenderOption = @import("render_option.zig").RenderOption;

var render_opt: RenderOption = undefined;

const Model = struct {
    selected: usize = 0,
    vlist: zz.components.virtual_list.VirtualList(HistoryItem) = .{},
    data: []const HistoryItem,
    tz: *const zeit.TimeZone,
    opt: *const RenderOption = undefined,

    pub fn init(self: *Model, ctx: *zz.Context) zz.Cmd(Msg) {
        const h: u16 = @intCast(@min(ctx.height, std.math.maxInt(u16)));

        render_opt = .{
            .tz = self.tz,
        };

        self.vlist.render_fn = &render;
        self.vlist.show_scrollbar = false;
        self.vlist.items = self.data;
        self.vlist.viewport_height = h - 2;
        self.vlist.cursor = self.data.len - 1;
        self.vlist.offset = self.data.len - self.vlist.viewport_height;

        self.selected = self.vlist.items.len - 1;

        return .none;
    }

    pub const Msg = union(enum) {
        key: zz.KeyEvent,
    };

    pub fn update(self: *Model, msg: Msg, ctx: *zz.Context) zz.Cmd(Msg) {
        switch (msg) {
            .key => |k| {
                switch (k.key) {
                    .char => |c| switch (c) {
                        'q' => return .quit,
                        else => {},
                    },
                    .down => {
                        if (self.selected == self.data.len - 1) {
                            self.selected = self.data.len - 1;
                        } else {
                            self.selected += 1;
                        }
                    },
                    .up => {
                        if (self.selected == 0) {
                            self.selected = 0;
                        } else {
                            self.selected -= 1;
                        }
                    },
                    .escape => return .quit,
                    .enter => {
                        const item = self.data[self.selected];
                        _ = ctx.setClipboard(item.command) catch false;
                        return .quit;
                    },
                    else => {},
                }
                self.vlist.update(k);
            },
        }
        return .none;
    }

    // Returning an error union lets every allocation below use `try`, instead
    // of each one needing its own `catch "..."` fallback.
    pub fn view(self: *Model, ctx: *const zz.Context) ![]const u8 {
        const alloc = ctx.allocator;
        const w: u16 = @intCast(@min(ctx.width, std.math.maxInt(u16)));
        const h: u16 = @intCast(@min(ctx.height, std.math.maxInt(u16)));

        self.vlist.viewport_height = h - 2;
        self.vlist.cursor_style = self.vlist.cursor_style.width(w);
        self.vlist.cursor_style = self.vlist.cursor_style.overflow(.ellipsis);
        self.vlist.cursor = self.selected;

        const footer = try (zz.Style{})
            .bg(zz.Color.white)
            .fg(zz.Color.black)
            .width(w)
            .render(alloc, "q: Quit");
        const list = self.vlist.view(alloc);

        return zz.join.vertical(alloc, .left, &.{ list, footer });
    }

    fn render(item: HistoryItem, _: usize, _: bool, allocator: std.mem.Allocator) []const u8 {
        const timeString = item.timeString(allocator, "%Y-%m-%d %H:%M:%S", render_opt.tz) catch "?";
        return std.fmt.allocPrint(allocator, "{s} {s}", .{ timeString, item.command }) catch "?";
    }
};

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
    _ = @import("history_item.zig");
    _ = @import("history_reader.zig");
    _ = @import("unmetafy.zig");
}
