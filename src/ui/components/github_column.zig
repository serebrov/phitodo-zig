const std = @import("std");
const vaxis = @import("vaxis");
const Cell = vaxis.Cell;

const Theme = @import("../theme.zig").Theme;

pub const GitHubIssue = struct {
    id: i64,
    number: i64,
    title: []const u8,
    html_url: []const u8,
    repository: []const u8,
    is_pr: bool,
};

pub const GitHubColumnState = struct {
    title: []const u8,
    items: []const GitHubIssue,
    selected_index: usize,
    scroll_offset: usize,
    focused: bool,

    pub fn init(title: []const u8) GitHubColumnState {
        return .{
            .title = title,
            .items = &[_]GitHubIssue{},
            .selected_index = 0,
            .scroll_offset = 0,
            .focused = false,
        };
    }

    pub fn setItems(self: *GitHubColumnState, items: []const GitHubIssue) void {
        self.items = items;
        if (self.selected_index >= items.len and items.len > 0) {
            self.selected_index = items.len - 1;
        } else if (items.len == 0) {
            self.selected_index = 0;
        }
    }

    pub fn selectedItem(self: *const GitHubColumnState) ?*const GitHubIssue {
        if (self.items.len == 0) return null;
        if (self.selected_index >= self.items.len) return null;
        return &self.items[self.selected_index];
    }

    pub fn selectNext(self: *GitHubColumnState) void {
        if (self.items.len == 0) return;
        if (self.selected_index + 1 < self.items.len) {
            self.selected_index += 1;
            self.adjustScroll(0);
        }
    }

    pub fn selectPrevious(self: *GitHubColumnState) void {
        if (self.selected_index > 0) {
            self.selected_index -= 1;
            self.adjustScroll(0);
        }
    }

    pub fn selectFirst(self: *GitHubColumnState) void {
        self.selected_index = 0;
        self.scroll_offset = 0;
    }

    pub fn selectLast(self: *GitHubColumnState) void {
        if (self.items.len > 0) {
            self.selected_index = self.items.len - 1;
            self.adjustScroll(0);
        }
    }

    fn adjustScroll(self: *GitHubColumnState, visible_height: usize) void {
        const height = if (visible_height > 0) visible_height else 15;

        if (self.selected_index < self.scroll_offset) {
            self.scroll_offset = self.selected_index;
        } else if (self.selected_index >= self.scroll_offset + height) {
            self.scroll_offset = self.selected_index - height + 1;
        }
    }
};

pub fn render(
    win: vaxis.Window,
    state: *GitHubColumnState,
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
    const title = std.fmt.bufPrint(&title_buf, " {s} ({d}) ", .{ state.title, state.items.len }) catch state.title;
    renderTitle(win, title, state.focused);

    if (content.height == 0) return;

    // Adjust scroll
    state.adjustScroll(content.height);

    if (state.items.len == 0) {
        renderLine(content, 0, "  No items", Theme.mutedStyle());
        return;
    }

    // Render visible items
    var row: usize = 0;
    var item_idx = state.scroll_offset;

    while (row < content.height and item_idx < state.items.len) : ({
        row += 1;
        item_idx += 1;
    }) {
        const item = &state.items[item_idx];
        const is_selected = item_idx == state.selected_index;
        renderItem(content, row, item, is_selected, state.focused);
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

fn renderItem(
    win: vaxis.Window,
    row: usize,
    item: *const GitHubIssue,
    selected: bool,
    focused: bool,
) void {
    if (row >= win.height) return;

    const style = if (selected and focused)
        Theme.selectedStyle()
    else if (selected)
        Theme.highlightedStyle()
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

    // Selection indicator
    if (selected and focused) {
        writeStr(win, row, &col, "> ", style);
    } else {
        writeStr(win, row, &col, "  ", style);
    }

    // Icon
    const icon = if (item.is_pr) "[P]" else "[#]";
    writeStr(win, row, &col, icon, style);
    writeStr(win, row, &col, " ", style);

    // Repository (truncated)
    const repo_max: usize = 15;
    var repo_buf: [32]u8 = undefined;
    const repo_display = if (item.repository.len > repo_max) blk: {
        @memcpy(repo_buf[0..repo_max - 3], item.repository[0 .. repo_max - 3]);
        @memcpy(repo_buf[repo_max - 3 .. repo_max], "...");
        break :blk repo_buf[0..repo_max];
    } else item.repository;

    writeStr(win, row, &col, repo_display, if (selected) style else Theme.dimmedStyle());
    writeStr(win, row, &col, " ", style);

    // Number
    var num_buf: [16]u8 = undefined;
    const num_str = std.fmt.bufPrint(&num_buf, "#{d} ", .{item.number}) catch "#?";
    writeStr(win, row, &col, num_str, if (selected) style else Theme.mutedStyle());

    // Title (truncated to fit)
    const remaining = if (win.width > col + 2) win.width - col - 2 else 0;
    var title_buf: [128]u8 = undefined;
    const title = if (item.title.len > remaining and remaining > 3) blk: {
        const truncated = remaining - 3;
        @memcpy(title_buf[0..truncated], item.title[0..truncated]);
        @memcpy(title_buf[truncated .. truncated + 3], "...");
        break :blk title_buf[0 .. truncated + 3];
    } else item.title;

    writeStr(win, row, &col, title, style);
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

fn writeStr(win: vaxis.Window, row: usize, col: *usize, text: []const u8, style: Cell.Style) void {
    var i: usize = 0;
    while (i < text.len and col.* < win.width) {
        const cp_len = std.unicode.utf8ByteSequenceLength(text[i]) catch 1;
        if (i + cp_len > text.len) break;

        const grapheme = text[i .. i + cp_len];
        const width = graphemeWidth(grapheme);

        if (col.* + width > win.width) break;

        win.writeCell(@intCast(col.*), @intCast(row), .{
            .char = .{ .grapheme = grapheme, .width = @intCast(width) },
            .style = style,
        });

        col.* += width;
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
