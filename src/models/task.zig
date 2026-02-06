const std = @import("std");
const Allocator = std.mem.Allocator;

pub const TaskStatus = enum {
    inbox,
    active,
    scheduled,
    completed,
    cancelled,

    pub fn asStr(self: TaskStatus) []const u8 {
        return switch (self) {
            .inbox => "inbox",
            .active => "active",
            .scheduled => "scheduled",
            .completed => "completed",
            .cancelled => "cancelled",
        };
    }

    pub fn fromStr(s: []const u8) ?TaskStatus {
        const map = std.StaticStringMap(TaskStatus).initComptime(.{
            .{ "inbox", .inbox },
            .{ "active", .active },
            .{ "scheduled", .scheduled },
            .{ "completed", .completed },
            .{ "cancelled", .cancelled },
        });
        return map.get(s);
    }

    pub fn symbol(self: TaskStatus) []const u8 {
        return switch (self) {
            .inbox => "[I]",
            .active => "[>]",
            .scheduled => "[S]",
            .completed => "[x]",
            .cancelled => "[-]",
        };
    }

    pub fn display(self: TaskStatus) []const u8 {
        return switch (self) {
            .inbox => "Inbox",
            .active => "Active",
            .scheduled => "Scheduled",
            .completed => "Completed",
            .cancelled => "Cancelled",
        };
    }

    pub fn cycle(self: TaskStatus) TaskStatus {
        return switch (self) {
            .inbox => .active,
            .active => .scheduled,
            .scheduled => .completed,
            .completed => .cancelled,
            .cancelled => .inbox,
        };
    }
};

pub const TaskPriority = enum {
    none,
    low,
    medium,
    high,

    pub fn asStr(self: TaskPriority) []const u8 {
        return switch (self) {
            .none => "none",
            .low => "low",
            .medium => "medium",
            .high => "high",
        };
    }

    pub fn fromStr(s: []const u8) ?TaskPriority {
        const map = std.StaticStringMap(TaskPriority).initComptime(.{
            .{ "none", .none },
            .{ "low", .low },
            .{ "medium", .medium },
            .{ "high", .high },
        });
        return map.get(s);
    }

    pub fn symbol(self: TaskPriority) []const u8 {
        return switch (self) {
            .none => "",
            .low => "!",
            .medium => "!!",
            .high => "!!!",
        };
    }

    pub fn display(self: TaskPriority) []const u8 {
        return switch (self) {
            .none => "None",
            .low => "Low",
            .medium => "Medium",
            .high => "High",
        };
    }

    pub fn shortcut(self: TaskPriority) []const u8 {
        return switch (self) {
            .none => "0",
            .low => "1",
            .medium => "2",
            .high => "3",
        };
    }

    pub fn fromShortcut(key: u8) ?TaskPriority {
        return switch (key) {
            '0' => .none,
            '1' => .low,
            '2' => .medium,
            '3' => .high,
            else => null,
        };
    }

    pub fn cycle(self: TaskPriority) TaskPriority {
        return switch (self) {
            .none => .low,
            .low => .medium,
            .medium => .high,
            .high => .none,
        };
    }
};

pub const TaskKind = enum {
    task,
    bug,
    feature,
    chore,
    gh_issue,
    gh_pr,
    gh_review,

    pub fn asStr(self: TaskKind) []const u8 {
        return switch (self) {
            .task => "task",
            .bug => "bug",
            .feature => "feature",
            .chore => "chore",
            .gh_issue => "gh_issue",
            .gh_pr => "gh_pr",
            .gh_review => "gh_review",
        };
    }

    pub fn fromStr(s: []const u8) ?TaskKind {
        const map = std.StaticStringMap(TaskKind).initComptime(.{
            .{ "task", .task },
            .{ "bug", .bug },
            .{ "feature", .feature },
            .{ "chore", .chore },
            .{ "gh_issue", .gh_issue },
            .{ "gh_pr", .gh_pr },
            .{ "gh_review", .gh_review },
        });
        return map.get(s);
    }

    pub fn symbol(self: TaskKind) []const u8 {
        return switch (self) {
            .task => "[T]",
            .bug => "[B]",
            .feature => "[F]",
            .chore => "[C]",
            .gh_issue => "[#]",
            .gh_pr => "[P]",
            .gh_review => "[R]",
        };
    }

    pub fn display(self: TaskKind) []const u8 {
        return switch (self) {
            .task => "Task",
            .bug => "Bug",
            .feature => "Feature",
            .chore => "Chore",
            .gh_issue => "Issue",
            .gh_pr => "PR",
            .gh_review => "Review",
        };
    }

    pub fn cycle(self: TaskKind) TaskKind {
        return switch (self) {
            .task => .bug,
            .bug => .feature,
            .feature => .chore,
            .chore => .gh_issue,
            .gh_issue => .gh_pr,
            .gh_pr => .gh_review,
            .gh_review => .task,
        };
    }
};

pub const TaskSize = enum {
    xs,
    s,
    m,
    l,

    pub fn asStr(self: TaskSize) []const u8 {
        return switch (self) {
            .xs => "xs",
            .s => "s",
            .m => "m",
            .l => "l",
        };
    }

    pub fn fromStr(s: []const u8) ?TaskSize {
        const map = std.StaticStringMap(TaskSize).initComptime(.{
            .{ "xs", .xs },
            .{ "s", .s },
            .{ "m", .m },
            .{ "l", .l },
        });
        return map.get(s);
    }

    pub fn display(self: TaskSize) []const u8 {
        return switch (self) {
            .xs => "XS",
            .s => "S",
            .m => "M",
            .l => "L",
        };
    }

    pub fn cycle(self: TaskSize) TaskSize {
        return switch (self) {
            .xs => .s,
            .s => .m,
            .m => .l,
            .l => .xs,
        };
    }
};

pub const Task = struct {
    allocator: Allocator,
    id: []const u8,
    title: []const u8,
    notes: ?[]const u8,
    created_at: i64,
    updated_at: i64,
    due_date: ?i64,
    start_date: ?i64,
    completed_at: ?i64,
    project_id: ?[]const u8,
    priority: TaskPriority,
    tags: std.array_list.Managed([]const u8),
    status: TaskStatus,
    order_index: i64,
    deleted: bool,
    kind: ?TaskKind,
    size: ?TaskSize,
    assignee: ?[]const u8,
    context_url: ?[]const u8,
    metadata: std.StringHashMap([]const u8),

    pub fn init(allocator: Allocator, title: []const u8) !Task {
        const id = try generateUuid(allocator);
        const now = std.time.timestamp();
        const title_copy = try allocator.dupe(u8, title);

        return Task{
            .allocator = allocator,
            .id = id,
            .title = title_copy,
            .notes = null,
            .created_at = now,
            .updated_at = now,
            .due_date = null,
            .start_date = null,
            .completed_at = null,
            .project_id = null,
            .priority = .none,
            .tags = std.array_list.Managed([]const u8).init(allocator),
            .status = .inbox,
            .order_index = 0,
            .deleted = false,
            .kind = null,
            .size = null,
            .assignee = null,
            .context_url = null,
            .metadata = std.StringHashMap([]const u8).init(allocator),
        };
    }

    pub fn initWithId(allocator: Allocator, id: []const u8, title: []const u8) !Task {
        const id_copy = try allocator.dupe(u8, id);
        const now = std.time.timestamp();
        const title_copy = try allocator.dupe(u8, title);

        return Task{
            .allocator = allocator,
            .id = id_copy,
            .title = title_copy,
            .notes = null,
            .created_at = now,
            .updated_at = now,
            .due_date = null,
            .start_date = null,
            .completed_at = null,
            .project_id = null,
            .priority = .none,
            .tags = std.array_list.Managed([]const u8).init(allocator),
            .status = .inbox,
            .order_index = 0,
            .deleted = false,
            .kind = null,
            .size = null,
            .assignee = null,
            .context_url = null,
            .metadata = std.StringHashMap([]const u8).init(allocator),
        };
    }

    pub fn deinit(self: *Task) void {
        self.allocator.free(self.id);
        self.allocator.free(self.title);
        if (self.notes) |n| self.allocator.free(n);
        if (self.project_id) |p| self.allocator.free(p);
        if (self.assignee) |a| self.allocator.free(a);
        if (self.context_url) |c| self.allocator.free(c);

        for (self.tags.items) |tag| {
            self.allocator.free(tag);
        }
        self.tags.deinit();

        var meta_iter = self.metadata.iterator();
        while (meta_iter.next()) |entry| {
            self.allocator.free(entry.key_ptr.*);
            self.allocator.free(entry.value_ptr.*);
        }
        self.metadata.deinit();
    }

    pub fn clone(self: *const Task, allocator: Allocator) !Task {
        var new_task = Task{
            .allocator = allocator,
            .id = try allocator.dupe(u8, self.id),
            .title = try allocator.dupe(u8, self.title),
            .notes = if (self.notes) |n| try allocator.dupe(u8, n) else null,
            .created_at = self.created_at,
            .updated_at = self.updated_at,
            .due_date = self.due_date,
            .start_date = self.start_date,
            .completed_at = self.completed_at,
            .project_id = if (self.project_id) |p| try allocator.dupe(u8, p) else null,
            .priority = self.priority,
            .tags = std.array_list.Managed([]const u8).init(allocator),
            .status = self.status,
            .order_index = self.order_index,
            .deleted = self.deleted,
            .kind = self.kind,
            .size = self.size,
            .assignee = if (self.assignee) |a| try allocator.dupe(u8, a) else null,
            .context_url = if (self.context_url) |c| try allocator.dupe(u8, c) else null,
            .metadata = std.StringHashMap([]const u8).init(allocator),
        };

        for (self.tags.items) |tag| {
            try new_task.tags.append(try allocator.dupe(u8, tag));
        }

        var meta_iter = self.metadata.iterator();
        while (meta_iter.next()) |entry| {
            try new_task.metadata.put(
                try allocator.dupe(u8, entry.key_ptr.*),
                try allocator.dupe(u8, entry.value_ptr.*),
            );
        }

        return new_task;
    }

    pub fn setTitle(self: *Task, title: []const u8) !void {
        const new_title = try self.allocator.dupe(u8, title);
        self.allocator.free(self.title);
        self.title = new_title;
        self.updated_at = std.time.timestamp();
    }

    pub fn setNotes(self: *Task, notes: ?[]const u8) !void {
        if (self.notes) |n| self.allocator.free(n);
        self.notes = if (notes) |n| try self.allocator.dupe(u8, n) else null;
        self.updated_at = std.time.timestamp();
    }

    pub fn setProjectId(self: *Task, project_id: ?[]const u8) !void {
        if (self.project_id) |p| self.allocator.free(p);
        self.project_id = if (project_id) |p| try self.allocator.dupe(u8, p) else null;
        self.updated_at = std.time.timestamp();
    }

    pub fn setAssignee(self: *Task, assignee: ?[]const u8) !void {
        if (self.assignee) |a| self.allocator.free(a);
        self.assignee = if (assignee) |a| try self.allocator.dupe(u8, a) else null;
        self.updated_at = std.time.timestamp();
    }

    pub fn setContextUrl(self: *Task, url: ?[]const u8) !void {
        if (self.context_url) |c| self.allocator.free(c);
        self.context_url = if (url) |u| try self.allocator.dupe(u8, u) else null;
        self.updated_at = std.time.timestamp();
    }

    pub fn addTag(self: *Task, tag: []const u8) !void {
        // Check if tag already exists
        for (self.tags.items) |existing| {
            if (std.mem.eql(u8, existing, tag)) return;
        }
        try self.tags.append(try self.allocator.dupe(u8, tag));
        self.updated_at = std.time.timestamp();
    }

    pub fn removeTag(self: *Task, tag: []const u8) void {
        var i: usize = 0;
        while (i < self.tags.items.len) {
            if (std.mem.eql(u8, self.tags.items[i], tag)) {
                self.allocator.free(self.tags.orderedRemove(i));
                self.updated_at = std.time.timestamp();
                return;
            }
            i += 1;
        }
    }

    pub fn setMetadata(self: *Task, key: []const u8, value: []const u8) !void {
        const key_copy = try self.allocator.dupe(u8, key);
        const value_copy = try self.allocator.dupe(u8, value);

        if (self.metadata.fetchRemove(key_copy)) |old| {
            self.allocator.free(old.key);
            self.allocator.free(old.value);
        }

        try self.metadata.put(key_copy, value_copy);
        self.updated_at = std.time.timestamp();
    }

    pub fn isCompleted(self: *const Task) bool {
        return self.status == .completed;
    }

    pub fn isOverdue(self: *const Task) bool {
        if (self.isCompleted()) return false;
        if (self.due_date) |due| {
            return due < todayTimestamp();
        }
        return false;
    }

    pub fn isDueToday(self: *const Task) bool {
        if (self.due_date) |due| {
            const today = todayTimestamp();
            const tomorrow = today + 86400;
            return due >= today and due < tomorrow;
        }
        return false;
    }

    pub fn markCompleted(self: *Task) void {
        self.status = .completed;
        self.completed_at = std.time.timestamp();
        self.updated_at = std.time.timestamp();
    }

    pub fn markUncompleted(self: *Task) void {
        self.status = .active;
        self.completed_at = null;
        self.updated_at = std.time.timestamp();
    }
};

fn todayTimestamp() i64 {
    const now = std.time.timestamp();
    // Floor to start of day (UTC)
    return @divFloor(now, 86400) * 86400;
}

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

pub fn formatDate(timestamp: i64, allocator: Allocator) ![]const u8 {
    const epoch_seconds = std.time.epoch.EpochSeconds{ .secs = @intCast(timestamp) };
    const day = epoch_seconds.getEpochDay();
    const year_day = day.calculateYearDay();
    const month_day = year_day.calculateMonthDay();

    return try std.fmt.allocPrint(allocator, "{d:0>4}-{d:0>2}-{d:0>2}", .{
        year_day.year,
        @intFromEnum(month_day.month),
        month_day.day_index + 1,
    });
}

pub fn parseDate(date_str: []const u8) ?i64 {
    // Parse YYYY-MM-DD format
    if (date_str.len != 10) return null;
    if (date_str[4] != '-' or date_str[7] != '-') return null;

    const year = std.fmt.parseInt(i32, date_str[0..4], 10) catch return null;
    const month = std.fmt.parseInt(u32, date_str[5..7], 10) catch return null;
    const day = std.fmt.parseInt(u32, date_str[8..10], 10) catch return null;

    if (month < 1 or month > 12) return null;
    if (day < 1 or day > 31) return null;

    // Calculate epoch timestamp manually
    // Days from 1970 to target year
    var days: i64 = 0;
    if (year >= 1970) {
        var y: u16 = 1970;
        while (y < year) : (y += 1) {
            days += if (std.time.epoch.isLeapYear(y)) 366 else 365;
        }
    } else {
        // For years before 1970, we need to subtract days
        var y: u16 = @intCast(year);
        while (y < 1970) : (y += 1) {
            days -= if (std.time.epoch.isLeapYear(y)) 366 else 365;
        }
    }

    // Days for months in target year
    const days_per_month = [_]u32{ 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 };
    var m: u32 = 1;
    const year_u16: u16 = @intCast(year);
    while (m < month) : (m += 1) {
        days += days_per_month[m - 1];
        if (m == 2 and std.time.epoch.isLeapYear(year_u16)) {
            days += 1;
        }
    }

    // Add day of month (1-based to 0-based)
    days += day - 1;

    return days * 86400;
}

test "task creation and modification" {
    const allocator = std.testing.allocator;

    var task = try Task.init(allocator, "Test task");
    defer task.deinit();

    try std.testing.expectEqualStrings("Test task", task.title);
    try std.testing.expect(task.status == .inbox);
    try std.testing.expect(task.priority == .none);

    try task.setTitle("Updated task");
    try std.testing.expectEqualStrings("Updated task", task.title);

    try task.addTag("work");
    try task.addTag("urgent");
    try std.testing.expect(task.tags.items.len == 2);

    task.removeTag("work");
    try std.testing.expect(task.tags.items.len == 1);
}

test "task status helpers" {
    const allocator = std.testing.allocator;

    var task = try Task.init(allocator, "Test");
    defer task.deinit();

    try std.testing.expect(!task.isCompleted());

    task.markCompleted();
    try std.testing.expect(task.isCompleted());
    try std.testing.expect(task.completed_at != null);

    task.markUncompleted();
    try std.testing.expect(!task.isCompleted());
    try std.testing.expect(task.completed_at == null);
}

test "date parsing" {
    const timestamp = parseDate("2024-06-15");
    try std.testing.expect(timestamp != null);

    try std.testing.expect(parseDate("invalid") == null);
    try std.testing.expect(parseDate("2024-13-01") == null);
}
