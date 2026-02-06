const std = @import("std");
const vaxis = @import("vaxis");
const Cell = vaxis.Cell;

const Theme = @import("../theme.zig").Theme;

pub fn render(win: vaxis.Window) void {
    // Calculate modal dimensions (centered, max 70x30)
    const modal_width = @min(win.width -| 4, 70);
    const modal_height = @min(win.height -| 4, 30);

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

    // Create bordered window - border is part of child() options
    const bordered = modal.child(.{
        .border = .{
            .where = .all,
            .style = Theme.borderStyle(true),
        },
    });

    // Draw title on the original modal window (on top of border)
    const title = " Keyboard Shortcuts ";
    var col: usize = 2;
    for (title) |c| {
        if (col >= modal.width - 1) break;
        modal.writeCell(@intCast(col), 0, .{
            .char = .{ .grapheme = &[_]u8{c}, .width = 1 },
            .style = Theme.highlightedStyle(),
        });
        col += 1;
    }

    // Get content area (add padding inside bordered area)
    const content = bordered.child(.{
        .x_off = 1,
        .y_off = 0,
        .width = @intCast(bordered.width -| 2),
        .height = @intCast(bordered.height),
    });

    var row: usize = 0;

    // Navigation section
    renderSection(content, &row, "Navigation");
    renderShortcut(content, &row, "1-9", "Switch views");
    renderShortcut(content, &row, "j/k", "Move down/up");
    renderShortcut(content, &row, "h/l", "Move left/right");
    renderShortcut(content, &row, "g/G", "First/last item");
    renderShortcut(content, &row, "Tab", "Cycle focus");
    renderShortcut(content, &row, "Enter", "Activate/confirm");
    row += 1;

    // Task actions section
    renderSection(content, &row, "Task Actions");
    renderShortcut(content, &row, "Space", "Toggle complete");
    renderShortcut(content, &row, "n", "New task");
    renderShortcut(content, &row, "N", "New project");
    renderShortcut(content, &row, "e", "Edit");
    renderShortcut(content, &row, "d", "Delete");
    renderShortcut(content, &row, "o", "Open URL");
    row += 1;

    // Priority section
    renderSection(content, &row, "Priority");
    renderShortcut(content, &row, "Alt+0", "None");
    renderShortcut(content, &row, "Alt+1", "Low");
    renderShortcut(content, &row, "Alt+2", "Medium");
    renderShortcut(content, &row, "Alt+3", "High");
    row += 1;

    // Other section
    renderSection(content, &row, "Other");
    renderShortcut(content, &row, "r", "Refresh");
    renderShortcut(content, &row, "?", "Toggle help");
    renderShortcut(content, &row, "Esc", "Close/cancel");
    renderShortcut(content, &row, "q", "Quit");
    row += 1;

    // Footer
    renderLine(content, row, "Press any key to close", Theme.mutedStyle());
}

fn renderSection(win: vaxis.Window, row: *usize, title: []const u8) void {
    if (row.* >= win.height) return;

    renderLine(win, row.*, title, Theme.highlightedStyle());
    row.* += 1;
}

fn renderShortcut(win: vaxis.Window, row: *usize, key: []const u8, description: []const u8) void {
    if (row.* >= win.height) return;

    // Key (padded to 12 chars)
    var col: usize = 2;
    for (key) |c| {
        if (col >= 14) break;
        win.writeCell(@intCast(col), @intCast(row.*), .{
            .char = .{ .grapheme = &[_]u8{c}, .width = 1 },
            .style = Theme.primaryStyle(),
        });
        col += 1;
    }

    // Padding
    while (col < 14) : (col += 1) {
        win.writeCell(@intCast(col), @intCast(row.*), .{
            .char = .{ .grapheme = " ", .width = 1 },
            .style = Theme.defaultStyle(),
        });
    }

    // Description
    for (description) |c| {
        if (col >= win.width) break;
        win.writeCell(@intCast(col), @intCast(row.*), .{
            .char = .{ .grapheme = &[_]u8{c}, .width = 1 },
            .style = Theme.dimmedStyle(),
        });
        col += 1;
    }

    row.* += 1;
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
