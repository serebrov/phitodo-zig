const std = @import("std");
const vaxis = @import("vaxis");
const Cell = vaxis.Cell;

const Theme = @import("../theme.zig").Theme;
const Task = @import("../../models/task.zig").Task;
const formatDate = @import("../../models/task.zig").formatDate;

pub fn render(
    win: vaxis.Window,
    task: ?*const Task,
    focused: bool,
    allocator: std.mem.Allocator,
) void {
    const border_style = Theme.borderStyle(focused);

    // Create bordered window - border is part of the child() options now
    const bordered = win.child(.{
        .border = .{
            .where = .all,
            .style = border_style,
        },
    });

    // Draw title on the original window (on top of border)
    renderTitle(win, " Details ", focused);

    // Content is inside the bordered area
    const content = bordered;

    if (task == null) {
        renderLine(content, 0, "No task selected", Theme.mutedStyle());
        return;
    }

    const t = task.?;
    var row: usize = 0;

    // Title (bold)
    renderLine(content, row, t.title, Theme.highlightedStyle());
    row += 2;

    // Status line: Status | Priority | Kind | Size
    var status_buf: [128]u8 = undefined;
    var status_len: usize = 0;

    const status_parts = [_][]const u8{
        "Status: ",
        t.status.display(),
    };
    for (status_parts) |part| {
        @memcpy(status_buf[status_len .. status_len + part.len], part);
        status_len += part.len;
    }

    if (t.priority != .none) {
        const prio_parts = [_][]const u8{ " | Priority: ", t.priority.display() };
        for (prio_parts) |part| {
            @memcpy(status_buf[status_len .. status_len + part.len], part);
            status_len += part.len;
        }
    }

    if (t.kind) |kind| {
        const kind_parts = [_][]const u8{ " | Kind: ", kind.display() };
        for (kind_parts) |part| {
            @memcpy(status_buf[status_len .. status_len + part.len], part);
            status_len += part.len;
        }
    }

    if (t.size) |size| {
        const size_parts = [_][]const u8{ " | Size: ", size.display() };
        for (size_parts) |part| {
            @memcpy(status_buf[status_len .. status_len + part.len], part);
            status_len += part.len;
        }
    }

    renderLine(content, row, status_buf[0..status_len], Theme.dimmedStyle());
    row += 2;

    // Notes
    renderLine(content, row, "Notes:", Theme.primaryStyle());
    row += 1;
    if (t.notes) |notes| {
        // Wrap notes text
        var start: usize = 0;
        const max_width = if (content.width > 2) content.width - 2 else 1;
        while (start < notes.len and row < content.height - 4) {
            const end = @min(start + max_width, notes.len);
            renderLine(content, row, notes[start..end], Theme.defaultStyle());
            row += 1;
            start = end;
        }
    } else {
        renderLine(content, row, "  (no notes)", Theme.mutedStyle());
        row += 1;
    }
    row += 1;

    // Metadata section
    renderLine(content, row, "Details:", Theme.primaryStyle());
    row += 1;

    // Due date
    if (t.due_date) |due| {
        const date_str = formatDate(due, allocator) catch "unknown";
        defer if (!std.mem.eql(u8, date_str, "unknown")) allocator.free(date_str);

        var due_buf: [64]u8 = undefined;
        const due_line = std.fmt.bufPrint(&due_buf, "  Due: {s}", .{date_str}) catch "  Due: unknown";

        const due_style = if (t.isOverdue())
            Theme.errorStyle()
        else if (t.isDueToday())
            Theme.warningStyle()
        else
            Theme.dimmedStyle();

        renderLine(content, row, due_line, due_style);
        row += 1;
    }

    // Created
    {
        const date_str = formatDate(t.created_at, allocator) catch "unknown";
        defer if (!std.mem.eql(u8, date_str, "unknown")) allocator.free(date_str);

        var created_buf: [64]u8 = undefined;
        const created_line = std.fmt.bufPrint(&created_buf, "  Created: {s}", .{date_str}) catch "  Created: unknown";
        renderLine(content, row, created_line, Theme.dimmedStyle());
        row += 1;
    }

    // Context URL
    if (t.context_url) |url| {
        row += 1;
        renderLine(content, row, "Link:", Theme.primaryStyle());
        row += 1;
        renderLine(content, row, url, Theme.infoStyle());
        row += 1;
    }

    // Tags
    if (t.tags.items.len > 0) {
        row += 1;
        renderLine(content, row, "Tags:", Theme.primaryStyle());
        row += 1;

        var tags_buf: [256]u8 = undefined;
        var tags_len: usize = 0;
        tags_buf[0] = ' ';
        tags_buf[1] = ' ';
        tags_len = 2;

        for (t.tags.items, 0..) |tag, i| {
            if (i > 0) {
                tags_buf[tags_len] = ',';
                tags_buf[tags_len + 1] = ' ';
                tags_len += 2;
            }
            tags_buf[tags_len] = '#';
            tags_len += 1;
            const copy_len = @min(tag.len, tags_buf.len - tags_len);
            @memcpy(tags_buf[tags_len .. tags_len + copy_len], tag[0..copy_len]);
            tags_len += copy_len;
        }

        renderLine(content, row, tags_buf[0..tags_len], accentStyle());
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

fn accentStyle() Cell.Style {
    return .{
        .fg = Theme.accent,
    };
}

// Add to Theme module reference
const ThemeExt = struct {
    pub fn accentStyle() Cell.Style {
        return .{
            .fg = Theme.accent,
        };
    }
};
