const std = @import("std");
const Allocator = std.mem.Allocator;

pub const Tag = struct {
    allocator: Allocator,
    id: []const u8,
    name: []const u8,
    color: ?[]const u8,

    pub fn init(allocator: Allocator, name: []const u8) !Tag {
        const id = try generateUuid(allocator);
        const name_copy = try allocator.dupe(u8, name);

        return Tag{
            .allocator = allocator,
            .id = id,
            .name = name_copy,
            .color = null,
        };
    }

    pub fn initWithId(allocator: Allocator, id: []const u8, name: []const u8) !Tag {
        const id_copy = try allocator.dupe(u8, id);
        const name_copy = try allocator.dupe(u8, name);

        return Tag{
            .allocator = allocator,
            .id = id_copy,
            .name = name_copy,
            .color = null,
        };
    }

    pub fn deinit(self: *Tag) void {
        self.allocator.free(self.id);
        self.allocator.free(self.name);
        if (self.color) |c| self.allocator.free(c);
    }

    pub fn clone(self: *const Tag, allocator: Allocator) !Tag {
        return Tag{
            .allocator = allocator,
            .id = try allocator.dupe(u8, self.id),
            .name = try allocator.dupe(u8, self.name),
            .color = if (self.color) |c| try allocator.dupe(u8, c) else null,
        };
    }

    pub fn setName(self: *Tag, name: []const u8) !void {
        const new_name = try self.allocator.dupe(u8, name);
        self.allocator.free(self.name);
        self.name = new_name;
    }

    pub fn setColor(self: *Tag, color: ?[]const u8) !void {
        if (self.color) |c| self.allocator.free(c);
        self.color = if (color) |c| try self.allocator.dupe(u8, c) else null;
    }

    pub fn displaySymbol(self: *const Tag) []const u8 {
        _ = self;
        return "#";
    }
};

fn generateUuid(allocator: Allocator) ![]const u8 {
    var uuid_bytes: [16]u8 = undefined;
    std.crypto.random.bytes(&uuid_bytes);

    // Set version 4
    uuid_bytes[6] = (uuid_bytes[6] & 0x0f) | 0x40;
    // Set variant
    uuid_bytes[8] = (uuid_bytes[8] & 0x3f) | 0x80;

    const uuid = try std.fmt.allocPrint(allocator, "{x:0>2}{x:0>2}{x:0>2}{x:0>2}-{x:0>2}{x:0>2}-{x:0>2}{x:0>2}-{x:0>2}{x:0>2}-{x:0>2}{x:0>2}{x:0>2}{x:0>2}{x:0>2}{x:0>2}", .{
        uuid_bytes[0],  uuid_bytes[1],  uuid_bytes[2],  uuid_bytes[3],
        uuid_bytes[4],  uuid_bytes[5],  uuid_bytes[6],  uuid_bytes[7],
        uuid_bytes[8],  uuid_bytes[9],  uuid_bytes[10], uuid_bytes[11],
        uuid_bytes[12], uuid_bytes[13], uuid_bytes[14], uuid_bytes[15],
    });

    return uuid;
}

test "tag creation" {
    const allocator = std.testing.allocator;

    var tag = try Tag.init(allocator, "urgent");
    defer tag.deinit();

    try std.testing.expectEqualStrings("urgent", tag.name);
    try std.testing.expectEqualStrings("#", tag.displaySymbol());
}
