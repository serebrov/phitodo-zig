const std = @import("std");
const vaxis = @import("vaxis");
const Cell = vaxis.Cell;

const Theme = @import("../theme.zig").Theme;

pub const ConfirmModal = struct {
    title: []const u8,
    message: []const u8,
    confirm_text: []const u8,
    cancel_text: []const u8,
    selected_confirm: bool,

    pub fn init(title: []const u8, message: []const u8) ConfirmModal {
        return .{
            .title = title,
            .message = message,
            .confirm_text = "Confirm",
            .cancel_text = "Cancel",
            .selected_confirm = false,
        };
    }

    pub fn delete(item_name: []const u8) ConfirmModal {
        _ = item_name;
        return .{
            .title = "Delete",
            .message = "Are you sure you want to delete this item?",
            .confirm_text = "Delete",
            .cancel_text = "Cancel",
            .selected_confirm = false,
        };
    }

    pub fn toggle(self: *ConfirmModal) void {
        self.selected_confirm = !self.selected_confirm;
    }
};

pub fn renderConfirmModal(
    win: vaxis.Window,
    modal: *const ConfirmModal,
) void {
    // Calculate modal dimensions (centered, max 50x8)
    const modal_width = @min(win.width -| 4, 50);
    const modal_height: usize = 8;

    const x_off = (win.width -| modal_width) / 2;
    const y_off = (win.height -| modal_height) / 2;

    // Create modal window
    const modal_win = win.child(.{
        .x_off = @intCast(x_off),
        .y_off = @intCast(y_off),
        .width = @intCast(modal_width),
        .height = @intCast(modal_height),
    });

    // Clear modal area
    for (0..modal_win.height) |row| {
        for (0..modal_win.width) |col| {
            modal_win.writeCell(@intCast(col), @intCast(row), .{
                .char = .{ .grapheme = " ", .width = 1 },
                .style = .{ .bg = Theme.background },
            });
        }
    }

    // Create bordered window - border is part of child() options
    const bordered = modal_win.child(.{
        .border = .{
            .where = .all,
            .style = Theme.borderStyle(true),
        },
    });

    // Draw title on the original modal window (on top of border)
    renderTitle(modal_win, modal.title);

    // Get content area (add padding inside bordered area)
    const content = bordered.child(.{
        .x_off = 1,
        .y_off = 1,
        .width = @intCast(bordered.width -| 2),
        .height = @intCast(bordered.height -| 2),
    });

    // Message
    renderLine(content, 0, modal.message, Theme.defaultStyle());

    // Buttons (row 3)
    const button_row: usize = 3;

    // Cancel button
    const cancel_style = if (!modal.selected_confirm)
        Cell.Style{ .fg = Theme.background, .bg = Theme.primary, .bold = true }
    else
        Theme.primaryStyle();

    var cancel_buf: [32]u8 = undefined;
    const cancel_text = std.fmt.bufPrint(&cancel_buf, " {s} ", .{modal.cancel_text}) catch modal.cancel_text;

    var col: usize = 2;
    for (cancel_text) |c| {
        if (col >= content.width) break;
        content.writeCell(@intCast(col), @intCast(button_row), .{
            .char = .{ .grapheme = &[_]u8{c}, .width = 1 },
            .style = cancel_style,
        });
        col += 1;
    }

    col += 2;

    // Confirm button
    const confirm_style = if (modal.selected_confirm)
        Cell.Style{ .fg = Theme.background, .bg = Theme.err, .bold = true }
    else
        Theme.errorStyle();

    var confirm_buf: [32]u8 = undefined;
    const confirm_text = std.fmt.bufPrint(&confirm_buf, " {s} ", .{modal.confirm_text}) catch modal.confirm_text;

    for (confirm_text) |c| {
        if (col >= content.width) break;
        content.writeCell(@intCast(col), @intCast(button_row), .{
            .char = .{ .grapheme = &[_]u8{c}, .width = 1 },
            .style = confirm_style,
        });
        col += 1;
    }
}

pub const NotificationModal = struct {
    message: []const u8,
    is_error: bool,

    pub fn info(message: []const u8) NotificationModal {
        return .{
            .message = message,
            .is_error = false,
        };
    }

    pub fn err(message: []const u8) NotificationModal {
        return .{
            .message = message,
            .is_error = true,
        };
    }
};

pub fn renderNotification(
    win: vaxis.Window,
    notification: *const NotificationModal,
) void {
    // Calculate dimensions (at bottom of screen)
    const msg_len = notification.message.len;
    const modal_width = @min(win.width -| 4, msg_len + 6);
    const modal_height: usize = 3;

    const x_off = (win.width -| modal_width) / 2;
    const y_off = win.height -| modal_height -| 2;

    // Create modal window
    const modal_win = win.child(.{
        .x_off = @intCast(x_off),
        .y_off = @intCast(y_off),
        .width = @intCast(modal_width),
        .height = @intCast(modal_height),
    });

    // Clear modal area
    const bg_color = if (notification.is_error) Theme.err else Theme.success;
    for (0..modal_win.height) |row| {
        for (0..modal_win.width) |col| {
            modal_win.writeCell(@intCast(col), @intCast(row), .{
                .char = .{ .grapheme = " ", .width = 1 },
                .style = .{ .bg = bg_color },
            });
        }
    }

    // Create bordered window - border is part of child() options
    const content = modal_win.child(.{
        .border = .{
            .where = .all,
            .style = .{ .fg = bg_color },
        },
    });

    const style = Cell.Style{
        .fg = Theme.background,
        .bg = bg_color,
        .bold = true,
    };

    const padding = (content.width -| notification.message.len) / 2;
    var col: usize = padding;
    for (notification.message) |c| {
        if (col >= content.width) break;
        content.writeCell(@intCast(col), 0, .{
            .char = .{ .grapheme = &[_]u8{c}, .width = 1 },
            .style = style,
        });
        col += 1;
    }
}

fn renderTitle(win: vaxis.Window, title: []const u8) void {
    const style = Theme.highlightedStyle();

    var buf: [64]u8 = undefined;
    const padded = std.fmt.bufPrint(&buf, " {s} ", .{title}) catch title;

    var col: usize = 2;
    for (padded) |c| {
        if (col >= win.width - 1) break;
        win.writeCell(@intCast(col), 0, .{
            .char = .{ .grapheme = &[_]u8{c}, .width = 1 },
            .style = style,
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
