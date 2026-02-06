const std = @import("std");
const vaxis = @import("vaxis");
const Cell = vaxis.Cell;

const Theme = @import("../theme.zig").Theme;
const FocusArea = @import("../theme.zig").FocusArea;

pub const StatusBarContext = struct {
    has_selection: bool,
    is_completed: bool,
    focus: FocusArea,

    pub fn init(focus: FocusArea) StatusBarContext {
        return .{
            .has_selection = false,
            .is_completed = false,
            .focus = focus,
        };
    }
};

pub fn render(
    win: vaxis.Window,
    context: *const StatusBarContext,
) void {
    // Fill background
    for (0..win.width) |col| {
        win.writeCell(@intCast(col), 0, .{
            .char = .{ .grapheme = " ", .width = 1 },
            .style = .{ .bg = Theme.secondary_bg },
        });
    }

    // Build shortcuts based on context
    var shortcuts: [16]Shortcut = undefined;
    var count: usize = 0;

    switch (context.focus) {
        .sidebar => {
            shortcuts[count] = .{ .key = "j/k", .action = "navigate" };
            count += 1;
            shortcuts[count] = .{ .key = "Enter", .action = "select" };
            count += 1;
            shortcuts[count] = .{ .key = "l", .action = "list" };
            count += 1;
            shortcuts[count] = .{ .key = "n", .action = "new task" };
            count += 1;
            shortcuts[count] = .{ .key = "N", .action = "new project" };
            count += 1;
            shortcuts[count] = .{ .key = "?", .action = "help" };
            count += 1;
            shortcuts[count] = .{ .key = "q", .action = "quit" };
            count += 1;
        },
        .list => {
            shortcuts[count] = .{ .key = "j/k", .action = "navigate" };
            count += 1;
            shortcuts[count] = .{ .key = "h", .action = "sidebar" };
            count += 1;
            shortcuts[count] = .{ .key = "l", .action = "details" };
            count += 1;
            if (context.has_selection) {
                const action = if (context.is_completed) "uncomplete" else "complete";
                shortcuts[count] = .{ .key = "Space", .action = action };
                count += 1;
                shortcuts[count] = .{ .key = "e", .action = "edit" };
                count += 1;
                shortcuts[count] = .{ .key = "d", .action = "delete" };
                count += 1;
                shortcuts[count] = .{ .key = "A-1-4", .action = "priority" };
                count += 1;
            }
            shortcuts[count] = .{ .key = "n", .action = "new" };
            count += 1;
            shortcuts[count] = .{ .key = "?", .action = "help" };
            count += 1;
        },
        .detail => {
            shortcuts[count] = .{ .key = "h", .action = "list" };
            count += 1;
            if (context.has_selection) {
                shortcuts[count] = .{ .key = "e", .action = "edit" };
                count += 1;
                const action = if (context.is_completed) "uncomplete" else "complete";
                shortcuts[count] = .{ .key = "Space", .action = action };
                count += 1;
                shortcuts[count] = .{ .key = "o", .action = "open URL" };
                count += 1;
            }
            shortcuts[count] = .{ .key = "?", .action = "help" };
            count += 1;
        },
    }

    // Render shortcuts
    var col: usize = 1;
    for (shortcuts[0..count], 0..) |shortcut, i| {
        if (i > 0) {
            // Separator
            if (col + 3 < win.width) {
                col = writeText(win, col, " | ", .{ .fg = Theme.muted, .bg = Theme.secondary_bg });
            }
        }

        // Key (highlighted)
        col = writeText(win, col, shortcut.key, .{ .fg = Theme.primary, .bg = Theme.secondary_bg, .bold = true });

        // Space
        if (col < win.width) {
            col = writeText(win, col, " ", .{ .bg = Theme.secondary_bg });
        }

        // Action (dimmed)
        col = writeText(win, col, shortcut.action, .{ .fg = Theme.dimmed, .bg = Theme.secondary_bg });
    }
}

fn writeText(win: vaxis.Window, start_col: usize, text: []const u8, style: Cell.Style) usize {
    var col = start_col;
    var i: usize = 0;
    while (i < text.len and col < win.width) {
        // Get the length of this UTF-8 character
        const cp_len = std.unicode.utf8ByteSequenceLength(text[i]) catch 1;
        if (i + cp_len > text.len) break;

        // Slice the grapheme from the original string
        const grapheme = text[i .. i + cp_len];

        win.writeCell(@intCast(col), 0, .{
            .char = .{ .grapheme = grapheme, .width = 1 },
            .style = style,
        });

        col += 1;
        i += cp_len;
    }
    return col;
}

const Shortcut = struct {
    key: []const u8,
    action: []const u8,
};
