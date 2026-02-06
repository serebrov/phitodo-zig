const std = @import("std");
const vaxis = @import("vaxis");
const Cell = vaxis.Cell;

const Theme = @import("../theme.zig").Theme;
const Task = @import("../../models/task.zig").Task;
const TaskStatus = @import("../../models/task.zig").TaskStatus;
const TaskPriority = @import("../../models/task.zig").TaskPriority;
const TaskKind = @import("../../models/task.zig").TaskKind;
const TaskSize = @import("../../models/task.zig").TaskSize;
const parseDate = @import("../../models/task.zig").parseDate;
const formatDate = @import("../../models/task.zig").formatDate;
const Project = @import("../../models/project.zig").Project;

pub const TaskFormField = enum {
    title,
    notes,
    due_date,
    project,
    priority,
    status,
    kind,
    size,

    pub fn next(self: TaskFormField) TaskFormField {
        return switch (self) {
            .title => .notes,
            .notes => .due_date,
            .due_date => .project,
            .project => .priority,
            .priority => .status,
            .status => .kind,
            .kind => .size,
            .size => .title,
        };
    }

    pub fn prev(self: TaskFormField) TaskFormField {
        return switch (self) {
            .title => .size,
            .notes => .title,
            .due_date => .notes,
            .project => .due_date,
            .priority => .project,
            .status => .priority,
            .kind => .status,
            .size => .kind,
        };
    }

    pub fn label(self: TaskFormField) []const u8 {
        return switch (self) {
            .title => "Title",
            .notes => "Notes",
            .due_date => "Due Date",
            .project => "Project",
            .priority => "Priority",
            .status => "Status",
            .kind => "Kind",
            .size => "Size",
        };
    }
};

pub const TaskFormState = struct {
    allocator: std.mem.Allocator,
    task: Task,
    is_new: bool,
    current_field: TaskFormField,

    // Text input fields
    title_input: std.array_list.Managed(u8),
    notes_input: std.array_list.Managed(u8),
    due_date_input: std.array_list.Managed(u8),

    // Selection fields
    available_projects: []const Project,
    selected_project_index: ?usize,

    // Cursor position for text fields
    cursor_pos: usize,

    pub fn newTask(allocator: std.mem.Allocator, projects: []const Project) !TaskFormState {
        const task = try Task.init(allocator, "");

        const title_input = std.array_list.Managed(u8).init(allocator);
        const notes_input = std.array_list.Managed(u8).init(allocator);
        const due_date_input = std.array_list.Managed(u8).init(allocator);

        return TaskFormState{
            .allocator = allocator,
            .task = task,
            .is_new = true,
            .current_field = .title,
            .title_input = title_input,
            .notes_input = notes_input,
            .due_date_input = due_date_input,
            .available_projects = projects,
            .selected_project_index = null,
            .cursor_pos = 0,
        };
    }

    pub fn editTask(allocator: std.mem.Allocator, task: *const Task, projects: []const Project) !TaskFormState {
        var cloned_task = try task.clone(allocator);
        errdefer cloned_task.deinit();

        var title_input = std.array_list.Managed(u8).init(allocator);
        try title_input.appendSlice(task.title);

        var notes_input = std.array_list.Managed(u8).init(allocator);
        if (task.notes) |notes| {
            try notes_input.appendSlice(notes);
        }

        var due_date_input = std.array_list.Managed(u8).init(allocator);
        if (task.due_date) |due| {
            const date_str = try formatDate(due, allocator);
            defer allocator.free(date_str);
            try due_date_input.appendSlice(date_str);
        }

        // Find project index
        var project_idx: ?usize = null;
        if (task.project_id) |pid| {
            for (projects, 0..) |p, i| {
                if (std.mem.eql(u8, p.id, pid)) {
                    project_idx = i;
                    break;
                }
            }
        }

        return TaskFormState{
            .allocator = allocator,
            .task = cloned_task,
            .is_new = false,
            .current_field = .title,
            .title_input = title_input,
            .notes_input = notes_input,
            .due_date_input = due_date_input,
            .available_projects = projects,
            .selected_project_index = project_idx,
            .cursor_pos = title_input.items.len,
        };
    }

    pub fn deinit(self: *TaskFormState) void {
        self.task.deinit();
        self.title_input.deinit();
        self.notes_input.deinit();
        self.due_date_input.deinit();
    }

    pub fn currentInput(self: *TaskFormState) *std.array_list.Managed(u8) {
        return switch (self.current_field) {
            .title => &self.title_input,
            .notes => &self.notes_input,
            .due_date => &self.due_date_input,
            else => &self.title_input,
        };
    }

    pub fn insertChar(self: *TaskFormState, c: u8) !void {
        switch (self.current_field) {
            .title, .notes, .due_date => {
                var input = self.currentInput();
                if (self.cursor_pos >= input.items.len) {
                    try input.append(c);
                } else {
                    try input.insert(self.cursor_pos, c);
                }
                self.cursor_pos += 1;
            },
            else => {},
        }
    }

    pub fn backspace(self: *TaskFormState) void {
        switch (self.current_field) {
            .title, .notes, .due_date => {
                if (self.cursor_pos > 0) {
                    var input = self.currentInput();
                    _ = input.orderedRemove(self.cursor_pos - 1);
                    self.cursor_pos -= 1;
                }
            },
            else => {},
        }
    }

    pub fn delete(self: *TaskFormState) void {
        switch (self.current_field) {
            .title, .notes, .due_date => {
                var input = self.currentInput();
                if (self.cursor_pos < input.items.len) {
                    _ = input.orderedRemove(self.cursor_pos);
                }
            },
            else => {},
        }
    }

    pub fn moveCursorLeft(self: *TaskFormState) void {
        if (self.cursor_pos > 0) {
            self.cursor_pos -= 1;
        }
    }

    pub fn moveCursorRight(self: *TaskFormState) void {
        const input = self.currentInput();
        if (self.cursor_pos < input.items.len) {
            self.cursor_pos += 1;
        }
    }

    pub fn moveCursorStart(self: *TaskFormState) void {
        self.cursor_pos = 0;
    }

    pub fn moveCursorEnd(self: *TaskFormState) void {
        self.cursor_pos = self.currentInput().items.len;
    }

    pub fn nextField(self: *TaskFormState) void {
        self.current_field = self.current_field.next();
        self.cursor_pos = self.currentInput().items.len;
    }

    pub fn prevField(self: *TaskFormState) void {
        self.current_field = self.current_field.prev();
        self.cursor_pos = self.currentInput().items.len;
    }

    pub fn cycleProject(self: *TaskFormState) void {
        if (self.available_projects.len == 0) {
            self.selected_project_index = null;
            return;
        }

        if (self.selected_project_index) |idx| {
            if (idx + 1 < self.available_projects.len) {
                self.selected_project_index = idx + 1;
            } else {
                self.selected_project_index = null;
            }
        } else {
            self.selected_project_index = 0;
        }
    }

    pub fn cyclePriority(self: *TaskFormState) void {
        self.task.priority = self.task.priority.cycle();
    }

    pub fn cycleStatus(self: *TaskFormState) void {
        self.task.status = self.task.status.cycle();
    }

    pub fn cycleKind(self: *TaskFormState) void {
        if (self.task.kind) |kind| {
            self.task.kind = kind.cycle();
        } else {
            self.task.kind = .task;
        }
    }

    pub fn cycleSize(self: *TaskFormState) void {
        if (self.task.size) |size| {
            const next_size = size.cycle();
            if (next_size == .xs and size == .l) {
                self.task.size = null;
            } else {
                self.task.size = next_size;
            }
        } else {
            self.task.size = .xs;
        }
    }

    pub fn cycleCurrentField(self: *TaskFormState) void {
        switch (self.current_field) {
            .project => self.cycleProject(),
            .priority => self.cyclePriority(),
            .status => self.cycleStatus(),
            .kind => self.cycleKind(),
            .size => self.cycleSize(),
            else => {},
        }
    }

    pub fn applyInputs(self: *TaskFormState) !void {
        // Apply title
        try self.task.setTitle(self.title_input.items);

        // Apply notes
        if (self.notes_input.items.len > 0) {
            try self.task.setNotes(self.notes_input.items);
        } else {
            try self.task.setNotes(null);
        }

        // Apply due date
        if (self.due_date_input.items.len > 0) {
            self.task.due_date = parseDate(self.due_date_input.items);
        } else {
            self.task.due_date = null;
        }

        // Apply project
        if (self.selected_project_index) |idx| {
            if (idx < self.available_projects.len) {
                try self.task.setProjectId(self.available_projects[idx].id);
            }
        } else {
            try self.task.setProjectId(null);
        }
    }

    pub fn isValid(self: *const TaskFormState) bool {
        return self.title_input.items.len > 0;
    }
};

pub fn render(
    win: vaxis.Window,
    state: *const TaskFormState,
) void {
    // Calculate modal dimensions (centered, max 60x22)
    const modal_width = @min(win.width -| 4, 60);
    const modal_height = @min(win.height -| 4, 22);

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
    const title = if (state.is_new) " New Task " else " Edit Task ";
    renderTitle(modal, title);

    // Get content area (add padding inside bordered area)
    const content = bordered.child(.{
        .x_off = 1,
        .y_off = 0,
        .width = @intCast(bordered.width -| 2),
        .height = @intCast(bordered.height),
    });

    var row: usize = 0;

    // Title field
    renderField(content, &row, .title, state.title_input.items, state);

    // Notes field
    renderField(content, &row, .notes, state.notes_input.items, state);

    // Due date field
    renderField(content, &row, .due_date, state.due_date_input.items, state);

    // Project field
    const project_value = if (state.selected_project_index) |idx|
        if (idx < state.available_projects.len) state.available_projects[idx].name else "(none)"
    else
        "(none)";
    renderSelectField(content, &row, .project, project_value, state);

    // Priority field
    renderSelectField(content, &row, .priority, state.task.priority.display(), state);

    // Status field
    renderSelectField(content, &row, .status, state.task.status.display(), state);

    // Kind field
    const kind_value = if (state.task.kind) |k| k.display() else "(none)";
    renderSelectField(content, &row, .kind, kind_value, state);

    // Size field
    const size_value = if (state.task.size) |s| s.display() else "(none)";
    renderSelectField(content, &row, .size, size_value, state);

    row += 1;

    // Help text
    renderLine(content, row, "Tab/Shift+Tab: Navigate  Enter: Save  Esc: Cancel", Theme.mutedStyle());
    row += 1;
    renderLine(content, row, "Space: Cycle options (for select fields)", Theme.mutedStyle());
}

fn renderTitle(win: vaxis.Window, title: []const u8) void {
    const style = Theme.highlightedStyle();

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

fn renderField(
    win: vaxis.Window,
    row: *usize,
    field: TaskFormField,
    value: []const u8,
    state: *const TaskFormState,
) void {
    const is_focused = state.current_field == field;
    const label_style = if (is_focused) Theme.primaryStyle() else Theme.dimmedStyle();
    const value_style = if (is_focused)
        Cell.Style{ .fg = Theme.foreground, .bold = true }
    else
        Theme.defaultStyle();

    // Label
    renderLine(win, row.*, field.label(), label_style);
    row.* += 1;

    // Value with cursor
    if (is_focused) {
        renderInputWithCursor(win, row.*, value, state.cursor_pos, value_style);
    } else {
        const display = if (value.len > 0) value else "_";
        renderLine(win, row.*, display, value_style);
    }
    row.* += 2;
}

fn renderSelectField(
    win: vaxis.Window,
    row: *usize,
    field: TaskFormField,
    value: []const u8,
    state: *const TaskFormState,
) void {
    const is_focused = state.current_field == field;
    const label_style = if (is_focused) Theme.primaryStyle() else Theme.dimmedStyle();
    const value_style = if (is_focused)
        Cell.Style{ .fg = Theme.foreground, .bold = true }
    else
        Theme.defaultStyle();

    // Label
    renderLine(win, row.*, field.label(), label_style);
    row.* += 1;

    // Value with arrows for select fields
    var buf: [64]u8 = undefined;
    const display = std.fmt.bufPrint(&buf, "< {s} >", .{value}) catch value;

    renderLine(win, row.*, display, value_style);
    row.* += 2;
}

fn renderInputWithCursor(
    win: vaxis.Window,
    row: usize,
    value: []const u8,
    cursor_pos: usize,
    style: Cell.Style,
) void {
    if (row >= win.height) return;

    var col: usize = 0;

    // Render text before cursor
    for (value[0..@min(cursor_pos, value.len)]) |c| {
        if (col >= win.width) break;
        win.writeCell(@intCast(col), @intCast(row), .{
            .char = .{ .grapheme = &[_]u8{c}, .width = 1 },
            .style = style,
        });
        col += 1;
    }

    // Render cursor
    if (col < win.width) {
        const cursor_char = if (cursor_pos < value.len) value[cursor_pos] else '_';
        win.writeCell(@intCast(col), @intCast(row), .{
            .char = .{ .grapheme = &[_]u8{cursor_char}, .width = 1 },
            .style = .{
                .fg = Theme.background,
                .bg = Theme.foreground,
            },
        });
        col += 1;
    }

    // Render text after cursor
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
