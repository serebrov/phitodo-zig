const std = @import("std");
const vaxis = @import("vaxis");
const Cell = vaxis.Cell;

const Theme = @import("../theme.zig").Theme;

pub const TogglEntry = struct {
    id: i64,
    description: []const u8,
    project_name: []const u8,
    duration_secs: i64,
    date: []const u8,
};

pub const ProjectDuration = struct {
    project_name: []const u8,
    duration_secs: i64,
};

pub const TogglChartState = struct {
    entries: []const TogglEntry,
    by_project: []const ProjectDuration,
    total_duration: i64,
    selected_index: usize,
    focused: bool,

    pub fn init() TogglChartState {
        return .{
            .entries = &[_]TogglEntry{},
            .by_project = &[_]ProjectDuration{},
            .total_duration = 0,
            .selected_index = 0,
            .focused = false,
        };
    }

    pub fn setData(
        self: *TogglChartState,
        entries: []const TogglEntry,
        by_project: []const ProjectDuration,
        total: i64,
    ) void {
        self.entries = entries;
        self.by_project = by_project;
        self.total_duration = total;
    }

    pub fn selectNext(self: *TogglChartState) void {
        if (self.by_project.len == 0) return;
        if (self.selected_index + 1 < self.by_project.len) {
            self.selected_index += 1;
        }
    }

    pub fn selectPrevious(self: *TogglChartState) void {
        if (self.selected_index > 0) {
            self.selected_index -= 1;
        }
    }
};

pub fn render(
    win: vaxis.Window,
    state: *const TogglChartState,
) void {
    const border_style = Theme.borderStyle(state.focused);

    // Create bordered window - border is part of child() options
    const content = win.child(.{
        .border = .{
            .where = .all,
            .style = border_style,
        },
    });

    // Draw title on the original window (on top of border)
    var title_buf: [64]u8 = undefined;
    const total_str = formatDuration(state.total_duration);
    const title = std.fmt.bufPrint(&title_buf, " Time Tracked ({s}) ", .{total_str}) catch " Time Tracked ";
    renderTitle(win, title, state.focused);

    if (state.by_project.len == 0) {
        renderLine(content, 0, "  No time entries", Theme.mutedStyle());
        return;
    }

    // Calculate max duration for bar scaling
    var max_duration: i64 = 1;
    for (state.by_project) |p| {
        if (p.duration_secs > max_duration) {
            max_duration = p.duration_secs;
        }
    }

    // Render project bars
    var row: usize = 0;
    for (state.by_project, 0..) |project, i| {
        if (row >= content.height) break;

        const is_selected = i == state.selected_index;
        renderProjectBar(content, row, &project, max_duration, is_selected, state.focused);
        row += 1;
    }

    // Recent entries section
    if (row + 2 < content.height) {
        row += 1;
        renderLine(content, row, "Recent Entries:", Theme.primaryStyle());
        row += 1;

        const max_entries = @min(state.entries.len, content.height - row);
        for (state.entries[0..max_entries]) |entry| {
            if (row >= content.height) break;
            renderEntry(content, row, &entry);
            row += 1;
        }
    }
}

fn renderTitle(win: vaxis.Window, title: []const u8, focused: bool) void {
    const style = if (focused) Theme.highlightedStyle() else Theme.dimmedStyle();

    var col: usize = 2;
    for (title) |c| {
        if (col >= win.width - 1) break;
        win.writeCell(@intCast(col), 0, .{
            .char = .{ .grapheme = &[_]u8{c}, .width = 1 },
            .style = style,
        });
        col += 1;
    }
}

fn renderProjectBar(
    win: vaxis.Window,
    row: usize,
    project: *const ProjectDuration,
    max_duration: i64,
    selected: bool,
    focused: bool,
) void {
    if (row >= win.height) return;

    const style = if (selected and focused)
        Theme.selectedStyle()
    else
        Theme.defaultStyle();

    // Fill row with background for selected items
    if (selected) {
        var col: usize = 0;
        while (col < win.width) : (col += 1) {
            win.writeCell(@intCast(col), @intCast(row), .{
                .char = .{ .grapheme = " ", .width = 1 },
                .style = style,
            });
        }
    }

    var col: usize = 0;

    // Project name (truncated to 20 chars)
    const name_max: usize = 20;
    var name_buf: [32]u8 = undefined;
    const name_display = if (project.project_name.len > name_max) blk: {
        @memcpy(name_buf[0..name_max - 3], project.project_name[0 .. name_max - 3]);
        @memcpy(name_buf[name_max - 3 .. name_max], "...");
        break :blk name_buf[0..name_max];
    } else project.project_name;

    for (name_display) |c| {
        if (col >= name_max) break;
        win.writeCell(@intCast(col), @intCast(row), .{
            .char = .{ .grapheme = &[_]u8{c}, .width = 1 },
            .style = style,
        });
        col += 1;
    }

    // Padding
    while (col < name_max + 1) : (col += 1) {
        win.writeCell(@intCast(col), @intCast(row), .{
            .char = .{ .grapheme = " ", .width = 1 },
            .style = style,
        });
    }

    // Bar
    const bar_max_width = if (win.width > name_max + 15) win.width - name_max - 15 else 10;
    const bar_width = @as(usize, @intCast(@divFloor(project.duration_secs * @as(i64, @intCast(bar_max_width)), max_duration)));

    const bar_style = if (selected and focused)
        style
    else
        Cell.Style{ .fg = Theme.primary };

    var bar_col: usize = 0;
    while (bar_col < bar_width and col < win.width - 10) : ({
        bar_col += 1;
        col += 1;
    }) {
        win.writeCell(@intCast(col), @intCast(row), .{
            .char = .{ .grapheme = "#", .width = 1 },
            .style = bar_style,
        });
    }

    // Duration
    const duration_str = formatDuration(project.duration_secs);
    col = win.width - duration_str.len - 2;
    for (duration_str) |c| {
        if (col >= win.width) break;
        win.writeCell(@intCast(col), @intCast(row), .{
            .char = .{ .grapheme = &[_]u8{c}, .width = 1 },
            .style = if (selected) style else Theme.dimmedStyle(),
        });
        col += 1;
    }
}

fn renderEntry(
    win: vaxis.Window,
    row: usize,
    entry: *const TogglEntry,
) void {
    if (row >= win.height) return;

    var col: usize = 2;

    // Duration
    const duration_str = formatDuration(entry.duration_secs);
    for (duration_str) |c| {
        if (col >= 12) break;
        win.writeCell(@intCast(col), @intCast(row), .{
            .char = .{ .grapheme = &[_]u8{c}, .width = 1 },
            .style = Theme.primaryStyle(),
        });
        col += 1;
    }

    while (col < 12) : (col += 1) {
        win.writeCell(@intCast(col), @intCast(row), .{
            .char = .{ .grapheme = " ", .width = 1 },
            .style = Theme.defaultStyle(),
        });
    }

    // Description
    const desc = if (entry.description.len > 0) entry.description else "(no description)";
    const max_desc = if (win.width > col + 2) win.width - col - 2 else 1;
    const desc_display = if (desc.len > max_desc) desc[0..max_desc] else desc;

    for (desc_display) |c| {
        if (col >= win.width - 2) break;
        win.writeCell(@intCast(col), @intCast(row), .{
            .char = .{ .grapheme = &[_]u8{c}, .width = 1 },
            .style = Theme.dimmedStyle(),
        });
        col += 1;
    }
}

fn renderLine(win: vaxis.Window, row: usize, text: []const u8, style: Cell.Style) void {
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

fn formatDuration(seconds: i64) []const u8 {
    const abs_secs = if (seconds < 0) -seconds else seconds;
    const hours = @divFloor(abs_secs, 3600);
    const mins = @divFloor(@mod(abs_secs, 3600), 60);

    // Static buffer for formatting
    const S = struct {
        var buf: [16]u8 = undefined;
    };

    const result = std.fmt.bufPrint(&S.buf, "{d}h {d}m", .{ hours, mins }) catch "0h 0m";
    return result;
}
