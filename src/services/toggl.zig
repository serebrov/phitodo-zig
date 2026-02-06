const std = @import("std");
const Allocator = std.mem.Allocator;
const http = std.http;

pub const TogglTimeEntry = struct {
    allocator: Allocator,
    id: i64,
    description: []const u8,
    duration: i64,
    start: []const u8,
    stop: ?[]const u8,
    project_id: ?i64,
    project_name: []const u8,

    pub fn deinit(self: *TogglTimeEntry) void {
        self.allocator.free(self.description);
        self.allocator.free(self.start);
        if (self.stop) |s| self.allocator.free(s);
        self.allocator.free(self.project_name);
    }

    pub fn durationSecs(self: *const TogglTimeEntry) i64 {
        if (self.duration < 0) {
            // Running timer - calculate from start time
            // For simplicity, return absolute value
            return -self.duration;
        }
        return self.duration;
    }

    pub fn formatDuration(self: *const TogglTimeEntry) []const u8 {
        const secs = self.durationSecs();
        const hours = @divFloor(secs, 3600);
        const mins = @divFloor(@mod(secs, 3600), 60);
        const seconds = @mod(secs, 60);

        const S = struct {
            var buf: [16]u8 = undefined;
        };

        const result = std.fmt.bufPrint(&S.buf, "{d:0>2}:{d:0>2}:{d:0>2}", .{
            @as(u32, @intCast(hours)),
            @as(u32, @intCast(mins)),
            @as(u32, @intCast(seconds)),
        }) catch "00:00:00";
        return result;
    }

    pub fn formatDurationShort(self: *const TogglTimeEntry) []const u8 {
        const secs = self.durationSecs();
        const hours = @divFloor(secs, 3600);
        const mins = @divFloor(@mod(secs, 3600), 60);

        const S = struct {
            var buf: [16]u8 = undefined;
        };

        const result = std.fmt.bufPrint(&S.buf, "{d}h {d}m", .{
            @as(u32, @intCast(hours)),
            @as(u32, @intCast(mins)),
        }) catch "0h 0m";
        return result;
    }
};

pub const TogglProject = struct {
    id: i64,
    name: []const u8,
};

pub const TogglData = struct {
    allocator: Allocator,
    entries: std.array_list.Managed(TogglTimeEntry),
    projects: std.AutoHashMap(i64, []const u8),
    total_duration: i64,

    pub fn init(allocator: Allocator) TogglData {
        return .{
            .allocator = allocator,
            .entries = std.array_list.Managed(TogglTimeEntry).init(allocator),
            .projects = std.AutoHashMap(i64, []const u8).init(allocator),
            .total_duration = 0,
        };
    }

    pub fn deinit(self: *TogglData) void {
        for (self.entries.items) |*entry| entry.deinit();
        self.entries.deinit();

        var iter = self.projects.valueIterator();
        while (iter.next()) |name| {
            self.allocator.free(name.*);
        }
        self.projects.deinit();
    }

    pub fn durationForDate(self: *const TogglData, date: []const u8) i64 {
        var total: i64 = 0;
        for (self.entries.items) |entry| {
            if (std.mem.startsWith(u8, entry.start, date)) {
                total += entry.durationSecs();
            }
        }
        return total;
    }

    pub fn durationByProject(self: *const TogglData, allocator: Allocator) !std.array_list.Managed(ProjectDuration) {
        var by_project = std.StringHashMap(i64).init(allocator);
        defer by_project.deinit();

        for (self.entries.items) |entry| {
            const name = if (entry.project_name.len > 0) entry.project_name else "(no project)";
            const existing = by_project.get(name) orelse 0;
            try by_project.put(name, existing + entry.durationSecs());
        }

        var result = std.array_list.Managed(ProjectDuration).init(allocator);
        var iter = by_project.iterator();
        while (iter.next()) |kv| {
            try result.append(.{
                .project_name = kv.key_ptr.*,
                .duration_secs = kv.value_ptr.*,
            });
        }

        // Sort by duration descending
        std.mem.sort(ProjectDuration, result.items, {}, struct {
            fn lessThan(_: void, a: ProjectDuration, b: ProjectDuration) bool {
                return a.duration_secs > b.duration_secs;
            }
        }.lessThan);

        return result;
    }
};

pub const ProjectDuration = struct {
    project_name: []const u8,
    duration_secs: i64,
};

pub const TogglService = struct {
    allocator: Allocator,
    token: []const u8,

    const base_url = "api.track.toggl.com";

    pub fn init(allocator: Allocator, token: []const u8) !TogglService {
        return .{
            .allocator = allocator,
            .token = try allocator.dupe(u8, token),
        };
    }

    pub fn deinit(self: *TogglService) void {
        self.allocator.free(self.token);
    }

    pub fn fetchData(self: *TogglService, days: u32) !TogglData {
        var data = TogglData.init(self.allocator);
        errdefer data.deinit();

        // Fetch projects first
        try self.fetchProjects(&data);

        // Fetch time entries
        try self.fetchTimeEntries(&data, days);

        // Calculate total duration
        for (data.entries.items) |entry| {
            data.total_duration += entry.durationSecs();
        }

        return data;
    }

    fn fetchProjects(self: *TogglService, data: *TogglData) !void {
        const path = "/api/v9/me/projects";
        const response = self.makeRequest(path) catch return;
        defer self.allocator.free(response);

        var parsed = std.json.parseFromSlice(std.json.Value, self.allocator, response, .{}) catch return;
        defer parsed.deinit();

        if (parsed.value != .array) return;

        for (parsed.value.array.items) |item| {
            if (item != .object) continue;
            const obj = item.object;

            const id = if (obj.get("id")) |v| switch (v) {
                .integer => |i| i,
                else => continue,
            } else continue;

            const name = if (obj.get("name")) |v| switch (v) {
                .string => |s| self.allocator.dupe(u8, s) catch continue,
                else => continue,
            } else continue;

            try data.projects.put(id, name);
        }
    }

    fn fetchTimeEntries(self: *TogglService, data: *TogglData, days: u32) !void {
        // Calculate date range
        const now = std.time.timestamp();
        const start_time = now - @as(i64, @intCast(days)) * 86400;

        // Format dates
        var start_buf: [32]u8 = undefined;
        var end_buf: [32]u8 = undefined;

        const start_date = formatIsoDate(start_time, &start_buf);
        const end_date = formatIsoDate(now, &end_buf);

        var path_buf: [256]u8 = undefined;
        const path = std.fmt.bufPrint(&path_buf, "/api/v9/me/time_entries?start_date={s}&end_date={s}&meta=true", .{ start_date, end_date }) catch return;

        const response = try self.makeRequest(path);
        defer self.allocator.free(response);

        var parsed = std.json.parseFromSlice(std.json.Value, self.allocator, response, .{}) catch return;
        defer parsed.deinit();

        // Handle both array and wrapped responses
        const items = switch (parsed.value) {
            .array => parsed.value.array.items,
            .object => |obj| if (obj.get("items")) |v| switch (v) {
                .array => v.array.items,
                else => return,
            } else return,
            else => return,
        };

        for (items) |item| {
            if (self.parseTimeEntry(item, data)) |entry| {
                try data.entries.append(entry);
            }
        }
    }

    fn parseTimeEntry(self: *TogglService, value: std.json.Value, data: *TogglData) ?TogglTimeEntry {
        if (value != .object) return null;
        const obj = value.object;

        const id = if (obj.get("id")) |v| switch (v) {
            .integer => |i| i,
            else => return null,
        } else return null;

        const description = if (obj.get("description")) |v| switch (v) {
            .string => |s| self.allocator.dupe(u8, s) catch return null,
            .null => self.allocator.dupe(u8, "") catch return null,
            else => self.allocator.dupe(u8, "") catch return null,
        } else self.allocator.dupe(u8, "") catch return null;

        const duration = if (obj.get("duration")) |v| switch (v) {
            .integer => |i| i,
            else => 0,
        } else 0;

        const start = if (obj.get("start")) |v| switch (v) {
            .string => |s| self.allocator.dupe(u8, s) catch {
                self.allocator.free(description);
                return null;
            },
            else => {
                self.allocator.free(description);
                return null;
            },
        } else {
            self.allocator.free(description);
            return null;
        };

        const stop: ?[]const u8 = if (obj.get("stop")) |v| switch (v) {
            .string => |s| self.allocator.dupe(u8, s) catch null,
            else => null,
        } else null;

        const project_id: ?i64 = if (obj.get("project_id")) |v| switch (v) {
            .integer => |i| i,
            else => null,
        } else if (obj.get("pid")) |v| switch (v) {
            .integer => |i| i,
            else => null,
        } else null;

        // Get project name from cache
        const project_name = if (project_id) |pid|
            if (data.projects.get(pid)) |name|
                self.allocator.dupe(u8, name) catch self.allocator.dupe(u8, "") catch ""
            else
                self.allocator.dupe(u8, "") catch ""
        else
            self.allocator.dupe(u8, "") catch "";

        return TogglTimeEntry{
            .allocator = self.allocator,
            .id = id,
            .description = description,
            .duration = duration,
            .start = start,
            .stop = stop,
            .project_id = project_id,
            .project_name = project_name,
        };
    }

    fn makeRequest(self: *TogglService, path: []const u8) ![]const u8 {
        var client = http.Client{ .allocator = self.allocator };
        defer client.deinit();

        // Build Basic auth header
        var auth_input_buf: [256]u8 = undefined;
        const auth_input = std.fmt.bufPrint(&auth_input_buf, "{s}:api_token", .{self.token}) catch return error.BufferTooSmall;

        var auth_output_buf: [512]u8 = undefined;
        const encoder = std.base64.standard;
        const auth_encoded = encoder.encode(&auth_output_buf, auth_input);

        var auth_header_buf: [600]u8 = undefined;
        const auth_header = std.fmt.bufPrint(&auth_header_buf, "Basic {s}", .{auth_encoded}) catch return error.BufferTooSmall;

        const uri = std.Uri{
            .scheme = "https",
            .host = .{ .raw = base_url },
            .path = .{ .raw = path },
        };

        var req = try client.open(.GET, uri, .{
            .extra_headers = &.{
                .{ .name = "Authorization", .value = auth_header },
                .{ .name = "Content-Type", .value = "application/json" },
            },
        });
        defer req.deinit();

        try req.send();
        try req.wait();

        if (req.status == .payment_required) {
            return error.RateLimited;
        }
        if (req.status == .forbidden) {
            return error.InvalidToken;
        }
        if (req.status != .ok) {
            return error.HttpError;
        }

        const body = try req.reader().readAllAlloc(self.allocator, 1024 * 1024);
        return body;
    }
};

fn formatIsoDate(timestamp: i64, buf: []u8) []const u8 {
    const epoch_seconds = std.time.epoch.EpochSeconds{ .secs = @intCast(timestamp) };
    const day = epoch_seconds.getEpochDay();
    const year_day = day.calculateYearDay();
    const month_day = year_day.calculateMonthDay();

    const result = std.fmt.bufPrint(buf, "{d:0>4}-{d:0>2}-{d:0>2}", .{
        year_day.year,
        @intFromEnum(month_day.month),
        month_day.day_index + 1,
    }) catch "2024-01-01";

    return result;
}

pub const TogglError = error{
    InvalidToken,
    RateLimited,
    NetworkError,
    ParseError,
};
