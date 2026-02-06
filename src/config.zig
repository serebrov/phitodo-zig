const std = @import("std");
const Allocator = std.mem.Allocator;
const fs = std.fs;

/// Application configuration
pub const Config = struct {
    allocator: Allocator,

    // GitHub settings
    github_token: ?[]const u8,
    github_username: ?[]const u8,

    // Toggl settings
    toggl_token: ?[]const u8,
    toggl_workspace_id: ?[]const u8,

    // UI settings
    theme: []const u8,

    // Paths
    data_dir: []const u8,
    config_file: []const u8,
    db_path: []const u8,

    pub fn init(allocator: Allocator) !Config {
        const home = std.posix.getenv("HOME") orelse "/tmp";
        const data_dir = try std.fmt.allocPrint(allocator, "{s}/.local/share/phitodo", .{home});
        const config_file = try std.fmt.allocPrint(allocator, "{s}/.config/phitodo/config.toml", .{home});
        const db_path = try std.fmt.allocPrint(allocator, "{s}/phitodo.db", .{data_dir});

        return Config{
            .allocator = allocator,
            .github_token = null,
            .github_username = null,
            .toggl_token = null,
            .toggl_workspace_id = null,
            .theme = try allocator.dupe(u8, "light"),
            .data_dir = data_dir,
            .config_file = config_file,
            .db_path = db_path,
        };
    }

    pub fn deinit(self: *Config) void {
        if (self.github_token) |t| self.allocator.free(t);
        if (self.github_username) |u| self.allocator.free(u);
        if (self.toggl_token) |t| self.allocator.free(t);
        if (self.toggl_workspace_id) |w| self.allocator.free(w);
        self.allocator.free(self.theme);
        self.allocator.free(self.data_dir);
        self.allocator.free(self.config_file);
        self.allocator.free(self.db_path);
    }

    pub fn ensureDirs(self: *const Config) !void {
        // Ensure data directory exists
        fs.makeDirAbsolute(self.data_dir) catch |e| {
            if (e != error.PathAlreadyExists) {
                // Try to create parent directories
                const parent = std.fs.path.dirname(self.data_dir) orelse return e;
                fs.makeDirAbsolute(parent) catch |e2| {
                    if (e2 != error.PathAlreadyExists) return e2;
                };
                fs.makeDirAbsolute(self.data_dir) catch |e3| {
                    if (e3 != error.PathAlreadyExists) return e3;
                };
            }
        };

        // Ensure config directory exists
        const config_dir = std.fs.path.dirname(self.config_file) orelse return;
        fs.makeDirAbsolute(config_dir) catch |e| {
            if (e != error.PathAlreadyExists) {
                const parent = std.fs.path.dirname(config_dir) orelse return e;
                fs.makeDirAbsolute(parent) catch |e2| {
                    if (e2 != error.PathAlreadyExists) return e2;
                };
                fs.makeDirAbsolute(config_dir) catch |e3| {
                    if (e3 != error.PathAlreadyExists) return e3;
                };
            }
        };
    }

    pub fn load(allocator: Allocator) !Config {
        var config = try Config.init(allocator);
        errdefer config.deinit();

        try config.ensureDirs();

        // Try to read config file
        const file = fs.openFileAbsolute(config.config_file, .{}) catch |e| {
            if (e == error.FileNotFound) {
                // Create default config file
                try config.save();
                return config;
            }
            return e;
        };
        defer file.close();

        const content = try file.readToEndAlloc(allocator, 1024 * 1024);
        defer allocator.free(content);

        try config.parseToml(content);

        return config;
    }

    fn parseToml(self: *Config, content: []const u8) !void {
        var lines = std.mem.splitScalar(u8, content, '\n');

        var current_section: enum { none, github, toggl, ui } = .none;

        while (lines.next()) |line| {
            const trimmed = std.mem.trim(u8, line, " \t\r");

            // Skip empty lines and comments
            if (trimmed.len == 0 or trimmed[0] == '#') continue;

            // Check for section headers
            if (trimmed[0] == '[') {
                if (std.mem.indexOf(u8, trimmed, "[github]") != null) {
                    current_section = .github;
                } else if (std.mem.indexOf(u8, trimmed, "[toggl]") != null) {
                    current_section = .toggl;
                } else if (std.mem.indexOf(u8, trimmed, "[ui]") != null) {
                    current_section = .ui;
                } else {
                    current_section = .none;
                }
                continue;
            }

            // Parse key = value
            if (std.mem.indexOf(u8, trimmed, "=")) |eq_pos| {
                const key = std.mem.trim(u8, trimmed[0..eq_pos], " \t");
                var value = std.mem.trim(u8, trimmed[eq_pos + 1 ..], " \t");

                // Remove quotes from value
                if (value.len >= 2 and value[0] == '"' and value[value.len - 1] == '"') {
                    value = value[1 .. value.len - 1];
                }

                // Skip empty values
                if (value.len == 0) continue;

                switch (current_section) {
                    .github => {
                        if (std.mem.eql(u8, key, "token")) {
                            if (self.github_token) |t| self.allocator.free(t);
                            self.github_token = try self.allocator.dupe(u8, value);
                        } else if (std.mem.eql(u8, key, "username")) {
                            if (self.github_username) |u| self.allocator.free(u);
                            self.github_username = try self.allocator.dupe(u8, value);
                        }
                    },
                    .toggl => {
                        if (std.mem.eql(u8, key, "token")) {
                            if (self.toggl_token) |t| self.allocator.free(t);
                            self.toggl_token = try self.allocator.dupe(u8, value);
                        } else if (std.mem.eql(u8, key, "workspace_id")) {
                            if (self.toggl_workspace_id) |w| self.allocator.free(w);
                            self.toggl_workspace_id = try self.allocator.dupe(u8, value);
                        }
                    },
                    .ui => {
                        if (std.mem.eql(u8, key, "theme")) {
                            self.allocator.free(self.theme);
                            self.theme = try self.allocator.dupe(u8, value);
                        }
                    },
                    .none => {},
                }
            }
        }
    }

    pub fn save(self: *const Config) !void {
        const file = try fs.createFileAbsolute(self.config_file, .{});
        defer file.close();

        // Build config content
        var buf: [4096]u8 = undefined;
        var fbs = std.io.fixedBufferStream(&buf);
        const writer = fbs.writer();

        try writer.writeAll("# phitodo configuration\n\n");

        try writer.writeAll("[github]\n");
        if (self.github_token) |t| {
            try writer.print("token = \"{s}\"\n", .{t});
        } else {
            try writer.writeAll("token = \"\"\n");
        }
        if (self.github_username) |u| {
            try writer.print("username = \"{s}\"\n", .{u});
        } else {
            try writer.writeAll("username = \"\"\n");
        }
        try writer.writeAll("\n");

        try writer.writeAll("[toggl]\n");
        if (self.toggl_token) |t| {
            try writer.print("token = \"{s}\"\n", .{t});
        } else {
            try writer.writeAll("token = \"\"\n");
        }
        if (self.toggl_workspace_id) |w| {
            try writer.print("workspace_id = \"{s}\"\n", .{w});
        } else {
            try writer.writeAll("workspace_id = \"\"\n");
        }
        try writer.writeAll("\n");

        try writer.writeAll("[ui]\n");
        try writer.print("theme = \"{s}\"\n", .{self.theme});

        // Write to file
        _ = try file.writeAll(fbs.getWritten());
    }

    pub fn setGithubToken(self: *Config, token: ?[]const u8) !void {
        if (self.github_token) |t| self.allocator.free(t);
        self.github_token = if (token) |t| try self.allocator.dupe(u8, t) else null;
    }

    pub fn setGithubUsername(self: *Config, username: ?[]const u8) !void {
        if (self.github_username) |u| self.allocator.free(u);
        self.github_username = if (username) |u| try self.allocator.dupe(u8, u) else null;
    }

    pub fn setTogglToken(self: *Config, token: ?[]const u8) !void {
        if (self.toggl_token) |t| self.allocator.free(t);
        self.toggl_token = if (token) |t| try self.allocator.dupe(u8, t) else null;
    }

    pub fn setTogglWorkspaceId(self: *Config, workspace_id: ?[]const u8) !void {
        if (self.toggl_workspace_id) |w| self.allocator.free(w);
        self.toggl_workspace_id = if (workspace_id) |w| try self.allocator.dupe(u8, w) else null;
    }

    pub fn hasGithubConfig(self: *const Config) bool {
        return self.github_token != null and self.github_token.?.len > 0;
    }

    pub fn hasTogglConfig(self: *const Config) bool {
        return self.toggl_token != null and self.toggl_token.?.len > 0;
    }
};
