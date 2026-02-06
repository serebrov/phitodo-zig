const std = @import("std");
const vaxis = @import("vaxis");
const Cell = vaxis.Cell;

const Theme = @import("../theme.zig").Theme;
const SidebarItem = @import("../theme.zig").SidebarItem;
const Project = @import("../../models/project.zig").Project;
const TaskCounts = @import("../../db/repository.zig").TaskCounts;

pub const SidebarState = struct {
    selected_item: SidebarItem,
    selected_project: ?[]const u8,
    projects: []const Project,
    focused: bool,
    counts: TaskCounts,

    // Track if we're in project section
    in_project_section: bool,
    project_index: usize,

    pub fn init() SidebarState {
        return .{
            .selected_item = .inbox,
            .selected_project = null,
            .projects = &[_]Project{},
            .focused = true,
            .counts = .{},
            .in_project_section = false,
            .project_index = 0,
        };
    }

    pub fn selectNext(self: *SidebarState) void {
        if (self.in_project_section) {
            // In project section
            if (self.project_index + 1 < self.projects.len) {
                self.project_index += 1;
                self.selected_project = self.projects[self.project_index].id;
            } else {
                // Move to footer section (review)
                self.in_project_section = false;
                self.selected_project = null;
                self.selected_item = .review;
            }
        } else {
            const current_idx = self.selected_item.toIndex();

            // If we're at completed and have projects, go to projects
            if (self.selected_item == .completed and self.projects.len > 0) {
                self.in_project_section = true;
                self.project_index = 0;
                self.selected_project = self.projects[0].id;
            } else if (current_idx + 1 < SidebarItem.count) {
                self.selected_item = SidebarItem.fromIndex(current_idx + 1) orelse self.selected_item;
            }
        }
    }

    pub fn selectPrevious(self: *SidebarState) void {
        if (self.in_project_section) {
            if (self.project_index > 0) {
                self.project_index -= 1;
                self.selected_project = self.projects[self.project_index].id;
            } else {
                // Move back to main section
                self.in_project_section = false;
                self.selected_project = null;
                self.selected_item = .completed;
            }
        } else {
            // If at review and have projects, go to last project
            if (self.selected_item == .review and self.projects.len > 0) {
                self.in_project_section = true;
                self.project_index = self.projects.len - 1;
                self.selected_project = self.projects[self.project_index].id;
            } else {
                const current_idx = self.selected_item.toIndex();
                if (current_idx > 0) {
                    self.selected_item = SidebarItem.fromIndex(current_idx - 1) orelse self.selected_item;
                }
            }
        }
    }

    pub fn selectFirst(self: *SidebarState) void {
        self.selected_item = .inbox;
        self.in_project_section = false;
        self.selected_project = null;
    }

    pub fn selectLast(self: *SidebarState) void {
        self.selected_item = .settings;
        self.in_project_section = false;
        self.selected_project = null;
    }

    pub fn selectItem(self: *SidebarState, item: SidebarItem) void {
        self.selected_item = item;
        self.in_project_section = false;
        self.selected_project = null;
    }

    pub fn selectProject(self: *SidebarState, project_id: []const u8) void {
        for (self.projects, 0..) |p, i| {
            if (std.mem.eql(u8, p.id, project_id)) {
                self.in_project_section = true;
                self.project_index = i;
                self.selected_project = p.id;
                return;
            }
        }
    }

    pub fn getCount(self: *const SidebarState, item: SidebarItem) usize {
        return switch (item) {
            .inbox => self.counts.inbox,
            .today => self.counts.today,
            .upcoming => self.counts.upcoming,
            .anytime => self.counts.anytime,
            .completed => self.counts.completed,
            .review => self.counts.review,
            else => 0,
        };
    }
};

pub fn render(
    win: vaxis.Window,
    state: *const SidebarState,
) void {
    const border_style = Theme.borderStyle(state.focused);

    // Create bordered window - border is part of child() options
    const content = win.child(.{
        .border = .{
            .where = .all,
            .style = border_style,
        },
    });

    var row: usize = 0;

    // Header
    renderLine(content, row, "* phitodo", Theme.highlightedStyle());
    row += 1;
    renderLine(content, row, "Task Manager", Theme.mutedStyle());
    row += 2;

    // Main navigation (Inbox through Completed)
    const main_items = [_]SidebarItem{ .inbox, .today, .upcoming, .anytime, .completed };
    for (main_items) |item| {
        const is_selected = !state.in_project_section and state.selected_item == item;
        renderNavItem(content, row, item, state.getCount(item), is_selected, state.focused);
        row += 1;
    }

    row += 1;

    // Projects section header
    renderLine(content, row, "Projects", Theme.dimmedStyle());
    row += 1;

    // Project items
    if (state.projects.len == 0) {
        renderLine(content, row, "  (none)", Theme.mutedStyle());
        row += 1;
    } else {
        for (state.projects, 0..) |project, i| {
            const is_selected = state.in_project_section and state.project_index == i;
            renderProjectItem(content, row, &project, is_selected, state.focused);
            row += 1;
        }
    }

    row += 1;

    // Footer navigation (Review through Settings)
    const footer_items = [_]SidebarItem{ .review, .github, .toggl, .settings };
    for (footer_items) |item| {
        const is_selected = !state.in_project_section and state.selected_item == item;
        renderNavItem(content, row, item, state.getCount(item), is_selected, state.focused);
        row += 1;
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
        const width = graphemeWidth(grapheme);

        if (col + width > win.width) break;

        win.writeCell(@intCast(col), @intCast(row), .{
            .char = .{ .grapheme = grapheme, .width = @intCast(width) },
            .style = style,
        });

        col += width;
        i += cp_len;
    }
}

fn renderNavItem(
    win: vaxis.Window,
    row: usize,
    item: SidebarItem,
    count: usize,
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

    // Fill entire row with background for selected items
    if (selected) {
        var col: usize = 0;
        while (col < win.width) : (col += 1) {
            win.writeCell(@intCast(col), @intCast(row), .{
                .char = .{ .grapheme = " ", .width = 1 },
                .style = style,
            });
        }
    }

    // Render components separately
    var col: usize = 0;

    // Icon
    col = writeTextAt(win, row, col, item.icon(), style);

    // Space
    col = writeTextAt(win, row, col, " ", style);

    // Label
    col = writeTextAt(win, row, col, item.label(), style);

    // Count if > 0
    if (count > 0) {
        col = writeTextAt(win, row, col, " (", style);
        var count_buf: [16]u8 = undefined;
        const count_str = std.fmt.bufPrint(&count_buf, "{d}", .{count}) catch "?";
        col = writeTextAt(win, row, col, count_str, style);
        col = writeTextAt(win, row, col, ")", style);
    }

    // Shortcut
    col = writeTextAt(win, row, col, " ", style);
    const shortcut_char = item.shortcut();
    var shortcut_buf: [1]u8 = .{shortcut_char};
    col = writeTextAt(win, row, col, &shortcut_buf, style);
}

fn writeTextAt(win: vaxis.Window, row: usize, start_col: usize, text: []const u8, style: Cell.Style) usize {
    var col = start_col;
    var i: usize = 0;
    while (i < text.len and col < win.width) {
        const cp_len = std.unicode.utf8ByteSequenceLength(text[i]) catch 1;
        if (i + cp_len > text.len) break;

        const grapheme = text[i .. i + cp_len];
        const width = graphemeWidth(grapheme);

        if (col + width > win.width) break;

        win.writeCell(@intCast(col), @intCast(row), .{
            .char = .{ .grapheme = grapheme, .width = @intCast(width) },
            .style = style,
        });

        col += width;
        i += cp_len;
    }
    return col;
}

fn renderProjectItem(
    win: vaxis.Window,
    row: usize,
    project: *const Project,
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

    // Fill entire row with background for selected items
    if (selected) {
        var col: usize = 0;
        while (col < win.width) : (col += 1) {
            win.writeCell(@intCast(col), @intCast(row), .{
                .char = .{ .grapheme = " ", .width = 1 },
                .style = style,
            });
        }
    }

    // Render components separately
    var col: usize = 0;
    col = writeTextAt(win, row, col, "  ", style);
    col = writeTextAt(win, row, col, project.displayIcon(), style);
    col = writeTextAt(win, row, col, " ", style);
    col = writeTextAt(win, row, col, project.name, style);
}

fn graphemeWidth(grapheme: []const u8) usize {
    // Most emoji and CJK characters are 2 cells wide
    if (grapheme.len > 2) return 2;
    if (grapheme.len == 1) return 1;

    // Check for common 2-byte sequences
    const cp = std.unicode.utf8Decode(grapheme) catch return 1;
    if (cp >= 0x1100) return 2; // CJK and emoji range
    return 1;
}
