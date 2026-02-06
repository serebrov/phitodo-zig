const std = @import("std");
const Allocator = std.mem.Allocator;

pub const Project = struct {
    allocator: Allocator,
    id: []const u8,
    name: []const u8,
    description: ?[]const u8,
    color: ?[]const u8,
    icon: ?[]const u8,
    order_index: i64,
    deleted: bool,

    pub fn init(allocator: Allocator, name: []const u8) !Project {
        const id = try generateUuid(allocator);
        const name_copy = try allocator.dupe(u8, name);

        return Project{
            .allocator = allocator,
            .id = id,
            .name = name_copy,
            .description = null,
            .color = null,
            .icon = null,
            .order_index = 0,
            .deleted = false,
        };
    }

    pub fn initWithId(allocator: Allocator, id: []const u8, name: []const u8) !Project {
        const id_copy = try allocator.dupe(u8, id);
        const name_copy = try allocator.dupe(u8, name);

        return Project{
            .allocator = allocator,
            .id = id_copy,
            .name = name_copy,
            .description = null,
            .color = null,
            .icon = null,
            .order_index = 0,
            .deleted = false,
        };
    }

    pub fn deinit(self: *Project) void {
        self.allocator.free(self.id);
        self.allocator.free(self.name);
        if (self.description) |d| self.allocator.free(d);
        if (self.color) |c| self.allocator.free(c);
        if (self.icon) |i| self.allocator.free(i);
    }

    pub fn clone(self: *const Project, allocator: Allocator) !Project {
        return Project{
            .allocator = allocator,
            .id = try allocator.dupe(u8, self.id),
            .name = try allocator.dupe(u8, self.name),
            .description = if (self.description) |d| try allocator.dupe(u8, d) else null,
            .color = if (self.color) |c| try allocator.dupe(u8, c) else null,
            .icon = if (self.icon) |i| try allocator.dupe(u8, i) else null,
            .order_index = self.order_index,
            .deleted = self.deleted,
        };
    }

    pub fn setName(self: *Project, name: []const u8) !void {
        const new_name = try self.allocator.dupe(u8, name);
        self.allocator.free(self.name);
        self.name = new_name;
    }

    pub fn setDescription(self: *Project, description: ?[]const u8) !void {
        if (self.description) |d| self.allocator.free(d);
        self.description = if (description) |d| try self.allocator.dupe(u8, d) else null;
    }

    pub fn setColor(self: *Project, color: ?[]const u8) !void {
        if (self.color) |c| self.allocator.free(c);
        self.color = if (color) |c| try self.allocator.dupe(u8, c) else null;
    }

    pub fn setIcon(self: *Project, icon: ?[]const u8) !void {
        if (self.icon) |i| self.allocator.free(i);
        self.icon = if (icon) |i| try self.allocator.dupe(u8, i) else null;
    }

    pub fn displayIcon(self: *const Project) []const u8 {
        if (self.icon) |i| {
            return i;
        }
        return "[D]";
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

test "project creation" {
    const allocator = std.testing.allocator;

    var project = try Project.init(allocator, "Test Project");
    defer project.deinit();

    try std.testing.expectEqualStrings("Test Project", project.name);
    try std.testing.expect(project.description == null);
    try std.testing.expectEqualStrings("[D]", project.displayIcon());
}
