const std = @import("std");
const vaxis = @import("vaxis");

const Theme = @import("../theme.zig").Theme;
const Config = @import("../../config.zig").Config;
const status_bar = @import("../components/status_bar.zig");
const StatusBarContext = @import("../components/status_bar.zig").StatusBarContext;
const FocusArea = @import("../theme.zig").FocusArea;

pub const SettingsField = enum {
    github_token,
    github_username,
    toggl_token,
    toggl_workspace_id,

    pub fn next(self: SettingsField) SettingsField {
        return switch (self) {
            .github_token => .github_username,
            .github_username => .toggl_token,
            .toggl_token => .toggl_workspace_id,
            .toggl_workspace_id => .github_token,
        };
    }

    pub fn prev(self: SettingsField) SettingsField {
        return switch (self) {
            .github_token => .toggl_workspace_id,
            .github_username => .github_token,
            .toggl_token => .github_username,
            .toggl_workspace_id => .toggl_token,
        };
    }

    pub fn label(self: SettingsField) []const u8 {
        return switch (self) {
            .github_token => "GitHub Token",
            .github_username => "GitHub Username",
            .toggl_token => "Toggl Token",
            .toggl_workspace_id => "Toggl Workspace ID",
        };
    }

    pub fn section(self: SettingsField) []const u8 {
        return switch (self) {
            .github_token, .github_username => "GitHub",
            .toggl_token, .toggl_workspace_id => "Toggl",
        };
    }
};

pub const SettingsView = struct {
    allocator: std.mem.Allocator,
    current_field: SettingsField,
    editing: bool,

    // Input buffers
    github_token: std.array_list.Managed(u8),
    github_username: std.array_list.Managed(u8),
    toggl_token: std.array_list.Managed(u8),
    toggl_workspace_id: std.array_list.Managed(u8),

    cursor_pos: usize,
    message: ?[]const u8,
    is_error: bool,

    pub fn init(allocator: std.mem.Allocator) !SettingsView {
        return .{
            .allocator = allocator,
            .current_field = .github_token,
            .editing = false,
            .github_token = std.array_list.Managed(u8).init(allocator),
            .github_username = std.array_list.Managed(u8).init(allocator),
            .toggl_token = std.array_list.Managed(u8).init(allocator),
            .toggl_workspace_id = std.array_list.Managed(u8).init(allocator),
            .cursor_pos = 0,
            .message = null,
            .is_error = false,
        };
    }

    pub fn deinit(self: *SettingsView) void {
        self.github_token.deinit();
        self.github_username.deinit();
        self.toggl_token.deinit();
        self.toggl_workspace_id.deinit();
    }

    pub fn loadFromConfig(self: *SettingsView, config: *const Config) !void {
        self.github_token.clearRetainingCapacity();
        if (config.github_token) |t| {
            try self.github_token.appendSlice(t);
        }

        self.github_username.clearRetainingCapacity();
        if (config.github_username) |u| {
            try self.github_username.appendSlice(u);
        }

        self.toggl_token.clearRetainingCapacity();
        if (config.toggl_token) |t| {
            try self.toggl_token.appendSlice(t);
        }

        self.toggl_workspace_id.clearRetainingCapacity();
        if (config.toggl_workspace_id) |w| {
            try self.toggl_workspace_id.appendSlice(w);
        }
    }

    pub fn saveToConfig(self: *const SettingsView, config: *Config) !void {
        if (self.github_token.items.len > 0) {
            try config.setGithubToken(self.github_token.items);
        } else {
            try config.setGithubToken(null);
        }

        if (self.github_username.items.len > 0) {
            try config.setGithubUsername(self.github_username.items);
        } else {
            try config.setGithubUsername(null);
        }

        if (self.toggl_token.items.len > 0) {
            try config.setTogglToken(self.toggl_token.items);
        } else {
            try config.setTogglToken(null);
        }

        if (self.toggl_workspace_id.items.len > 0) {
            try config.setTogglWorkspaceId(self.toggl_workspace_id.items);
        } else {
            try config.setTogglWorkspaceId(null);
        }

        try config.save();
    }

    pub fn currentInput(self: *SettingsView) *std.array_list.Managed(u8) {
        return switch (self.current_field) {
            .github_token => &self.github_token,
            .github_username => &self.github_username,
            .toggl_token => &self.toggl_token,
            .toggl_workspace_id => &self.toggl_workspace_id,
        };
    }

    pub fn selectNext(self: *SettingsView) void {
        if (!self.editing) {
            self.current_field = self.current_field.next();
            self.cursor_pos = self.currentInput().items.len;
        }
    }

    pub fn selectPrevious(self: *SettingsView) void {
        if (!self.editing) {
            self.current_field = self.current_field.prev();
            self.cursor_pos = self.currentInput().items.len;
        }
    }

    pub fn startEditing(self: *SettingsView) void {
        self.editing = true;
        self.cursor_pos = self.currentInput().items.len;
    }

    pub fn stopEditing(self: *SettingsView) void {
        self.editing = false;
    }

    pub fn insertChar(self: *SettingsView, c: u8) !void {
        if (!self.editing) return;

        var input = self.currentInput();
        if (self.cursor_pos >= input.items.len) {
            try input.append(c);
        } else {
            try input.insert(self.cursor_pos, c);
        }
        self.cursor_pos += 1;
    }

    pub fn backspace(self: *SettingsView) void {
        if (!self.editing) return;
        if (self.cursor_pos > 0) {
            _ = self.currentInput().orderedRemove(self.cursor_pos - 1);
            self.cursor_pos -= 1;
        }
    }

    pub fn moveCursorLeft(self: *SettingsView) void {
        if (self.cursor_pos > 0) {
            self.cursor_pos -= 1;
        }
    }

    pub fn moveCursorRight(self: *SettingsView) void {
        if (self.cursor_pos < self.currentInput().items.len) {
            self.cursor_pos += 1;
        }
    }

    pub fn showMessage(self: *SettingsView, msg: []const u8, is_err: bool) void {
        self.message = msg;
        self.is_error = is_err;
    }

    pub fn clearMessage(self: *SettingsView) void {
        self.message = null;
    }

    pub fn render(self: *SettingsView, win: vaxis.Window) void {
        if (win.height < 3) return;

        // Create bordered window - border is part of child() options
        const bordered = win.child(.{
            .border = .{
                .where = .all,
                .style = Theme.borderStyle(true),
            },
        });

        // Draw title on the original window (on top of border)
        const title = " Settings ";
        var col: usize = 2;
        for (title) |c| {
            if (col >= win.width - 1) break;
            win.writeCell(@intCast(col), 0, .{
                .char = .{ .grapheme = &[_]u8{c}, .width = 1 },
                .style = Theme.highlightedStyle(),
            });
            col += 1;
        }

        // Get content area (add padding inside bordered area)
        const content = bordered.child(.{
            .x_off = 1,
            .y_off = 1,
            .width = @intCast(bordered.width -| 2),
            .height = @intCast(bordered.height -| 2),
        });

        var row: usize = 0;

        // GitHub section
        renderSectionHeader(content, &row, "GitHub Integration");
        renderField(content, &row, .github_token, self.github_token.items, self);
        renderField(content, &row, .github_username, self.github_username.items, self);
        row += 1;

        // Toggl section
        renderSectionHeader(content, &row, "Toggl Integration");
        renderField(content, &row, .toggl_token, self.toggl_token.items, self);
        renderField(content, &row, .toggl_workspace_id, self.toggl_workspace_id.items, self);
        row += 1;

        // Help text
        row += 1;
        if (self.editing) {
            renderLine(content, row, "Enter: Save  Esc: Cancel", Theme.mutedStyle());
        } else {
            renderLine(content, row, "j/k: Navigate  Enter: Edit  s: Save all", Theme.mutedStyle());
        }

        // Message
        if (self.message) |msg| {
            row += 2;
            const style = if (self.is_error) Theme.errorStyle() else Theme.successStyle();
            renderLine(content, row, msg, style);
        }
    }
};

fn renderSectionHeader(win: vaxis.Window, row: *usize, title: []const u8) void {
    if (row.* >= win.height) return;

    renderLine(win, row.*, title, Theme.highlightedStyle());
    row.* += 1;
    row.* += 1;
}

fn renderField(
    win: vaxis.Window,
    row: *usize,
    field: SettingsField,
    value: []const u8,
    state: *const SettingsView,
) void {
    if (row.* >= win.height) return;

    const is_selected = state.current_field == field;
    const is_editing = is_selected and state.editing;

    // Label
    const label_style = if (is_selected) Theme.primaryStyle() else Theme.dimmedStyle();
    renderLine(win, row.*, field.label(), label_style);
    row.* += 1;

    if (row.* >= win.height) return;

    // Value
    const display_value = if (value.len > 0) blk: {
        // Mask tokens
        if (field == .github_token or field == .toggl_token) {
            if (value.len > 4) {
                break :blk "****";
            }
        }
        break :blk value;
    } else "(not set)";

    if (is_editing) {
        renderInputWithCursor(win, row.*, value, state.cursor_pos);
    } else {
        const value_style = if (value.len > 0) Theme.defaultStyle() else Theme.mutedStyle();
        var buf: [128]u8 = undefined;
        const padded = std.fmt.bufPrint(&buf, "  {s}", .{display_value}) catch display_value;
        renderLine(win, row.*, padded, value_style);
    }

    row.* += 2;
}

fn renderInputWithCursor(
    win: vaxis.Window,
    row: usize,
    value: []const u8,
    cursor_pos: usize,
) void {
    if (row >= win.height) return;

    const style = vaxis.Cell.Style{
        .fg = Theme.foreground,
        .bold = true,
    };
    const cursor_style = vaxis.Cell.Style{
        .fg = Theme.background,
        .bg = Theme.foreground,
    };

    var col: usize = 2;

    // Text before cursor
    for (value[0..@min(cursor_pos, value.len)]) |c| {
        if (col >= win.width) break;
        win.writeCell(@intCast(col), @intCast(row), .{
            .char = .{ .grapheme = &[_]u8{c}, .width = 1 },
            .style = style,
        });
        col += 1;
    }

    // Cursor
    if (col < win.width) {
        const cursor_char = if (cursor_pos < value.len) value[cursor_pos] else '_';
        win.writeCell(@intCast(col), @intCast(row), .{
            .char = .{ .grapheme = &[_]u8{cursor_char}, .width = 1 },
            .style = cursor_style,
        });
        col += 1;
    }

    // Text after cursor
    if (cursor_pos < value.len) {
        for (value[cursor_pos + 1 ..]) |c| {
            if (col >= win.width) break;
            win.writeCell(@intCast(col), @intCast(row), .{
                .char = .{ .grapheme = &[_]u8{c}, .width = 1 },
                .style = style,
            });
            col += 1;
        }
    }
}

fn renderLine(win: vaxis.Window, row: usize, text: []const u8, style: vaxis.Cell.Style) void {
    if (row >= win.height) return;

    var col: usize = 0;
    var i: usize = 0;
    while (i < text.len and col < win.width) {
        const cp_len = std.unicode.utf8ByteSequenceLength(text[i]) catch 1;
        if (i + cp_len > text.len) break;

        const grapheme = text[i .. i + cp_len];
        const gwidth = graphemeWidth(grapheme);

        if (col + gwidth > win.width) break;

        win.writeCell(@intCast(col), @intCast(row), .{
            .char = .{ .grapheme = grapheme, .width = @intCast(gwidth) },
            .style = style,
        });

        col += gwidth;
        i += cp_len;
    }
}

fn graphemeWidth(grapheme: []const u8) usize {
    if (grapheme.len > 2) return 2;
    if (grapheme.len == 1) return 1;
    const cp = std.unicode.utf8Decode(grapheme) catch return 1;
    if (cp >= 0x1100) return 2;
    return 1;
}
