const std = @import("std");
const vaxis = @import("vaxis");
const Cell = vaxis.Cell;

const Theme = @import("../theme.zig").Theme;
const Task = @import("../../models/task.zig").Task;
const TaskPriority = @import("../../models/task.zig").TaskPriority;
const formatDate = @import("../../models/task.zig").formatDate;

pub const TaskListState = struct {
    tasks: []const Task,
    selected_index: usize,
    scroll_offset: usize,
    focused: bool,
    title: []const u8,
    allocator: std.mem.Allocator,

    pub fn init(allocator: std.mem.Allocator, title: []const u8) TaskListState {
        return .{
            .tasks = &[_]Task{},
            .selected_index = 0,
            .scroll_offset = 0,
            .focused = false,
            .title = title,
            .allocator = allocator,
        };
    }

    pub fn setTasks(self: *TaskListState, tasks: []const Task) void {
        self.tasks = tasks;
        if (self.selected_index >= tasks.len and tasks.len > 0) {
            self.selected_index = tasks.len - 1;
        } else if (tasks.len == 0) {
            self.selected_index = 0;
        }
        self.adjustScroll(0);
    }

    pub fn selectedTask(self: *const TaskListState) ?*const Task {
        if (self.tasks.len == 0) return null;
        if (self.selected_index >= self.tasks.len) return null;
        return &self.tasks[self.selected_index];
    }

    pub fn selectNext(self: *TaskListState) void {
        if (self.tasks.len == 0) return;
        if (self.selected_index + 1 < self.tasks.len) {
            self.selected_index += 1;
            self.adjustScroll(0);
        }
    }

    pub fn selectPrevious(self: *TaskListState) void {
        if (self.selected_index > 0) {
            self.selected_index -= 1;
            self.adjustScroll(0);
        }
    }

    pub fn selectFirst(self: *TaskListState) void {
        self.selected_index = 0;
        self.scroll_offset = 0;
    }

    pub fn selectLast(self: *TaskListState) void {
        if (self.tasks.len > 0) {
            self.selected_index = self.tasks.len - 1;
            self.adjustScroll(0);
        }
    }

    fn adjustScroll(self: *TaskListState, visible_height: usize) void {
        const height = if (visible_height > 0) visible_height else 20;

        if (self.selected_index < self.scroll_offset) {
            self.scroll_offset = self.selected_index;
        } else if (self.selected_index >= self.scroll_offset + height) {
            self.scroll_offset = self.selected_index - height + 1;
        }
    }
};

pub fn render(
    win: vaxis.Window,
    state: *TaskListState,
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
    const title = std.fmt.bufPrint(&title_buf, " {s} ({d}) ", .{ state.title, state.tasks.len }) catch state.title;
    renderTitle(win, title, state.focused);

    if (content.height == 0) return;

    // Adjust scroll
    state.adjustScroll(content.height);

    if (state.tasks.len == 0) {
        renderLine(content, 0, "  No tasks", Theme.mutedStyle());
        return;
    }

    // Render visible tasks
    var row: usize = 0;
    var task_idx = state.scroll_offset;

    while (row < content.height and task_idx < state.tasks.len) : ({
        row += 1;
        task_idx += 1;
    }) {
        const task = &state.tasks[task_idx];
        const is_selected = task_idx == state.selected_index;
        renderTaskItem(content, row, task, is_selected, state.focused, state.allocator);
    }
}

fn renderTitle(win: vaxis.Window, title: []const u8, focused: bool) void {
    const style = if (focused) Theme.highlightedStyle() else Theme.dimmedStyle();

    // Render at top border, offset by 2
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

fn renderTaskItem(
    win: vaxis.Window,
    row: usize,
    task: *const Task,
    selected: bool,
    focused: bool,
    allocator: std.mem.Allocator,
) void {
    if (row >= win.height) return;

    const is_completed = task.isCompleted();
    const is_overdue = task.isOverdue();

    const base_style = if (selected and focused)
        Theme.selectedStyle()
    else if (selected)
        Theme.highlightedStyle()
    else
        Theme.statusStyle(is_completed, is_overdue);

    // Fill entire row with background for selected items
    if (selected) {
        var col: usize = 0;
        while (col < win.width) : (col += 1) {
            win.writeCell(@intCast(col), @intCast(row), .{
                .char = .{ .grapheme = " ", .width = 1 },
                .style = base_style,
            });
        }
    }

    var col: usize = 0;

    // Selection indicator
    if (selected and focused) {
        writeStr(win, row, &col, "> ", base_style);
    } else {
        writeStr(win, row, &col, "  ", base_style);
    }

    // Checkbox
    if (is_completed) {
        writeStr(win, row, &col, "[x] ", base_style);
    } else {
        writeStr(win, row, &col, "[ ] ", base_style);
    }

    // Priority indicator
    if (task.priority != .none) {
        const priority_style = if (selected and focused)
            base_style
        else
            Cell.Style{ .fg = Theme.priorityColor(task.priority), .bold = true };
        writeStr(win, row, &col, task.priority.symbol(), priority_style);
        writeStr(win, row, &col, " ", base_style);
    }

    // Kind indicator
    if (task.kind) |kind| {
        writeStr(win, row, &col, kind.symbol(), base_style);
        writeStr(win, row, &col, " ", base_style);
    }

    // Size indicator
    if (task.size) |size| {
        writeStr(win, row, &col, "[", base_style);
        writeStr(win, row, &col, size.display(), base_style);
        writeStr(win, row, &col, "] ", base_style);
    }

    // Title (truncated to fit)
    const remaining = if (win.width > col + 15) win.width - col - 15 else 0;
    var title_buf: [128]u8 = undefined;
    const title = if (task.title.len > remaining and remaining > 3) blk: {
        const truncated = @min(task.title.len, remaining - 3);
        @memcpy(title_buf[0..truncated], task.title[0..truncated]);
        @memcpy(title_buf[truncated .. truncated + 3], "...");
        break :blk title_buf[0 .. truncated + 3];
    } else task.title;

    writeStr(win, row, &col, title, base_style);

    // Due date
    if (task.due_date) |due| {
        const date_str = formatDate(due, allocator) catch return;
        defer allocator.free(date_str);

        const date_style = if (selected and focused)
            base_style
        else if (is_overdue)
            Theme.errorStyle()
        else if (task.isDueToday())
            Theme.warningStyle()
        else
            Theme.dimmedStyle();

        writeStr(win, row, &col, " (", date_style);
        writeStr(win, row, &col, date_str, date_style);
        writeStr(win, row, &col, ")", date_style);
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
