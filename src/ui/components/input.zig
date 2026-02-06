const std = @import("std");
const vaxis = @import("vaxis");
const Cell = vaxis.Cell;

const Theme = @import("../theme.zig").Theme;

pub const InputState = struct {
    allocator: std.mem.Allocator,
    value: std.array_list.Managed(u8),
    cursor: usize,
    prompt: []const u8,
    placeholder: []const u8,

    pub fn init(allocator: std.mem.Allocator, prompt: []const u8) InputState {
        return .{
            .allocator = allocator,
            .value = std.array_list.Managed(u8).init(allocator),
            .cursor = 0,
            .prompt = prompt,
            .placeholder = "",
        };
    }

    pub fn deinit(self: *InputState) void {
        self.value.deinit();
    }

    pub fn withPlaceholder(self: *InputState, placeholder: []const u8) *InputState {
        self.placeholder = placeholder;
        return self;
    }

    pub fn withValue(self: *InputState, value: []const u8) !*InputState {
        self.value.clearRetainingCapacity();
        try self.value.appendSlice(value);
        self.cursor = value.len;
        return self;
    }

    pub fn insert(self: *InputState, c: u8) !void {
        if (self.cursor >= self.value.items.len) {
            try self.value.append(c);
        } else {
            try self.value.insert(self.cursor, c);
        }
        self.cursor += 1;
    }

    pub fn backspace(self: *InputState) void {
        if (self.cursor > 0) {
            _ = self.value.orderedRemove(self.cursor - 1);
            self.cursor -= 1;
        }
    }

    pub fn delete(self: *InputState) void {
        if (self.cursor < self.value.items.len) {
            _ = self.value.orderedRemove(self.cursor);
        }
    }

    pub fn moveLeft(self: *InputState) void {
        if (self.cursor > 0) {
            self.cursor -= 1;
        }
    }

    pub fn moveRight(self: *InputState) void {
        if (self.cursor < self.value.items.len) {
            self.cursor += 1;
        }
    }

    pub fn moveStart(self: *InputState) void {
        self.cursor = 0;
    }

    pub fn moveEnd(self: *InputState) void {
        self.cursor = self.value.items.len;
    }

    pub fn clear(self: *InputState) void {
        self.value.clearRetainingCapacity();
        self.cursor = 0;
    }

    pub fn getValue(self: *const InputState) []const u8 {
        return self.value.items;
    }

    pub fn isEmpty(self: *const InputState) bool {
        return self.value.items.len == 0;
    }
};

pub fn renderInput(
    win: vaxis.Window,
    row: usize,
    state: *const InputState,
    focused: bool,
) void {
    if (row >= win.height) return;

    const style = if (focused) Theme.defaultStyle() else Theme.dimmedStyle();
    const cursor_style = Cell.Style{
        .fg = Theme.background,
        .bg = Theme.foreground,
    };

    var col: usize = 0;

    // Render prompt
    for (state.prompt) |c| {
        if (col >= win.width) break;
        win.writeCell(@intCast(col), @intCast(row), .{
            .char = .{ .grapheme = &[_]u8{c}, .width = 1 },
            .style = Theme.primaryStyle(),
        });
        col += 1;
    }

    // Render value or placeholder
    const text = if (state.value.items.len > 0)
        state.value.items
    else
        state.placeholder;

    const is_placeholder = state.value.items.len == 0;
    const text_style = if (is_placeholder) Theme.mutedStyle() else style;

    if (focused and !is_placeholder) {
        // Render with cursor
        for (text[0..@min(state.cursor, text.len)]) |c| {
            if (col >= win.width) break;
            win.writeCell(@intCast(col), @intCast(row), .{
                .char = .{ .grapheme = &[_]u8{c}, .width = 1 },
                .style = text_style,
            });
            col += 1;
        }

        // Cursor
        if (col < win.width) {
            const cursor_char = if (state.cursor < text.len) text[state.cursor] else ' ';
            win.writeCell(@intCast(col), @intCast(row), .{
                .char = .{ .grapheme = &[_]u8{cursor_char}, .width = 1 },
                .style = cursor_style,
            });
            col += 1;
        }

        // Rest of text
        if (state.cursor < text.len) {
            for (text[state.cursor + 1 ..]) |c| {
                if (col >= win.width) break;
                win.writeCell(@intCast(col), @intCast(row), .{
                    .char = .{ .grapheme = &[_]u8{c}, .width = 1 },
                    .style = text_style,
                });
                col += 1;
            }
        }
    } else {
        // Render without cursor
        for (text) |c| {
            if (col >= win.width) break;
            win.writeCell(@intCast(col), @intCast(row), .{
                .char = .{ .grapheme = &[_]u8{c}, .width = 1 },
                .style = text_style,
            });
            col += 1;
        }

        // Show cursor at end if focused and empty
        if (focused and is_placeholder and col < win.width) {
            win.writeCell(@intCast(col), @intCast(row), .{
                .char = .{ .grapheme = "_", .width = 1 },
                .style = cursor_style,
            });
        }
    }
}

pub fn renderInputModal(
    win: vaxis.Window,
    state: *const InputState,
    title: []const u8,
) void {
    // Calculate modal dimensions (centered, max 60x5)
    const modal_width = @min(win.width -| 4, 60);
    const modal_height: usize = 5;

    const x_off = (win.width -| modal_width) / 2;
    const y_off = (win.height -| modal_height) / 2;

    // Create modal window
    const modal = win.child(.{
        .x_off = x_off,
        .y_off = y_off,
        .width = @intCast(modal_width),
        .height = @intCast(modal_height),
    });

    // Clear modal area
    for (0..modal.height) |row| {
        for (0..modal.width) |col| {
            modal.writeCell(@intCast(col), @intCast(row), .{
                .char = .{ .grapheme = " ", .width = 1 },
                .style = .{ .bg = Theme.background },
            });
        }
    }

    // Draw border
    modal.drawBorder(.{
        .style = Theme.borderStyle(true),
    });

    // Draw title
    var title_buf: [64]u8 = undefined;
    const padded_title = std.fmt.bufPrint(&title_buf, " {s} ", .{title}) catch title;
    var col: usize = 2;
    for (padded_title) |c| {
        if (col >= modal.width - 1) break;
        modal.writeCell(@intCast(col), 0, .{
            .char = .{ .grapheme = &[_]u8{c}, .width = 1 },
            .style = Theme.highlightedStyle(),
        });
        col += 1;
    }

    // Get content area
    const content = modal.child(.{
        .x_off = 2,
        .y_off = 2,
        .width = @intCast(modal.width -| 4),
        .height = @intCast(1),
    });

    // Render input
    renderInput(content, 0, state, true);
}

pub fn renderSearchBar(
    win: vaxis.Window,
    state: *const InputState,
    focused: bool,
) void {
    const border_style = Theme.borderStyle(focused);

    // Draw border
    win.drawBorder(.{
        .style = border_style,
    });

    // Get content area
    const content = win.child(.{
        .x_off = 1,
        .y_off = 0,
        .width = @intCast(win.width -| 2),
        .height = @intCast(1),
    });

    // Search icon
    const icon_style = if (state.value.items.len > 0 or focused)
        Theme.primaryStyle()
    else
        Theme.mutedStyle();

    content.writeCell(0, 0, .{
        .char = .{ .grapheme = "/", .width = 1 },
        .style = icon_style,
    });

    // Input
    const input_area = content.child(.{
        .x_off = 3,
        .y_off = 0,
        .width = @intCast(content.width -| 3),
        .height = @intCast(1),
    });

    renderInput(input_area, 0, state, focused);
}
