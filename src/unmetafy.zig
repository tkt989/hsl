const std = @import("std");

const META: u8 = 0x83;

pub fn unmetafy(content: []u8) []u8 {
    var read_idx: usize = 0;
    var write_idx: usize = 0;

    while (read_idx < content.len) : (read_idx += 1) {
        if (content[read_idx] == META and read_idx + 1 < content.len) {
            read_idx += 1;
            content[write_idx] = content[read_idx] ^ 0x20;
        } else {
            content[write_idx] = content[read_idx];
        }
        write_idx += 1;
    }
    return content[0..write_idx];
}

test "unmetafy" {
    // metatifed "カタカナ"
    var metafied = [_]u8{ 0xe3, 0x82, 0xab, 0xe3, 0x82, 0xbf, 0xe3, 0x82, 0xab, 0xe3, 0x83, 0xa3, 0x83, 0xaa };
    const unmetafied = unmetafy(&metafied);
    try std.testing.expectEqualStrings("カタカナ", unmetafied);
}
