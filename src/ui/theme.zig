const vaxis = @import("vaxis");

pub const Color = vaxis.Cell.Color;
pub const Style = vaxis.Cell.Style;

/// Theme colors for the application (light theme)
pub const Theme = struct {
    // Base colors
    pub const background = Color{ .rgb = .{ 255, 255, 255 } };
    pub const secondary_bg = Color{ .rgb = .{ 250, 250, 250 } };
    pub const foreground = Color{ .rgb = .{ 30, 30, 30 } };
    pub const dimmed = Color{ .rgb = .{ 70, 70, 70 } };
    pub const muted = Color{ .rgb = .{ 100, 100, 100 } };
    pub const border = Color{ .rgb = .{ 200, 200, 200 } };

    // Accent colors
    pub const primary = Color{ .rgb = .{ 0, 90, 180 } };
    pub const secondary = Color{ .rgb = .{ 20, 140, 50 } };
    pub const accent = Color{ .rgb = .{ 160, 60, 130 } };

    // Status colors
    pub const success = Color{ .rgb = .{ 20, 140, 50 } };
    pub const warning = Color{ .rgb = .{ 180, 120, 0 } };
    pub const err = Color{ .rgb = .{ 190, 30, 30 } };
    pub const info = Color{ .rgb = .{ 0, 90, 180 } };

    // Priority colors
    pub fn priorityColor(priority: @import("../models/task.zig").TaskPriority) Color {
        return switch (priority) {
            .high => err,
            .medium => warning,
            .low => success,
            .none => muted,
        };
    }

    // Styles
    pub fn defaultStyle() Style {
        return .{
            .fg = foreground,
            .bg = background,
        };
    }

    pub fn selectedStyle() Style {
        return .{
            .fg = Color{ .rgb = .{ 255, 255, 255 } },
            .bg = primary,
            .bold = true,
        };
    }

    pub fn highlightedStyle() Style {
        return .{
            .fg = primary,
            .bold = true,
        };
    }

    pub fn dimmedStyle() Style {
        return .{
            .fg = dimmed,
        };
    }

    pub fn mutedStyle() Style {
        return .{
            .fg = muted,
        };
    }

    pub fn primaryStyle() Style {
        return .{
            .fg = primary,
        };
    }

    pub fn successStyle() Style {
        return .{
            .fg = success,
        };
    }

    pub fn warningStyle() Style {
        return .{
            .fg = warning,
        };
    }

    pub fn errorStyle() Style {
        return .{
            .fg = err,
        };
    }

    pub fn infoStyle() Style {
        return .{
            .fg = info,
        };
    }

    pub fn borderStyle(focused: bool) Style {
        return .{
            .fg = if (focused) primary else border,
        };
    }

    pub fn completedStyle() Style {
        return .{
            .fg = dimmed,
            .strikethrough = true,
        };
    }

    pub fn overdueStyle() Style {
        return .{
            .fg = err,
        };
    }

    pub fn statusStyle(is_completed: bool, is_overdue: bool) Style {
        if (is_completed) {
            return completedStyle();
        } else if (is_overdue) {
            return overdueStyle();
        }
        return defaultStyle();
    }
};

/// Sidebar navigation items
pub const SidebarItem = enum {
    inbox,
    today,
    upcoming,
    anytime,
    completed,
    review,
    github,
    toggl,
    settings,

    pub fn icon(self: SidebarItem) []const u8 {
        return switch (self) {
            .inbox => "[I]",
            .today => "[T]",
            .upcoming => "[U]",
            .anytime => "[A]",
            .completed => "[x]",
            .review => "[R]",
            .github => "[G]",
            .toggl => "[O]",
            .settings => "[S]",
        };
    }

    pub fn label(self: SidebarItem) []const u8 {
        return switch (self) {
            .inbox => "Inbox",
            .today => "Today",
            .upcoming => "Upcoming",
            .anytime => "Anytime",
            .completed => "Completed",
            .review => "Review",
            .github => "GitHub",
            .toggl => "Toggl",
            .settings => "Settings",
        };
    }

    pub fn shortcut(self: SidebarItem) u8 {
        return switch (self) {
            .inbox => '1',
            .today => '2',
            .upcoming => '3',
            .anytime => '4',
            .completed => '5',
            .review => '6',
            .github => '7',
            .toggl => '8',
            .settings => '9',
        };
    }

    pub fn fromShortcut(key: u8) ?SidebarItem {
        return switch (key) {
            '1' => .inbox,
            '2' => .today,
            '3' => .upcoming,
            '4' => .anytime,
            '5' => .completed,
            '6' => .review,
            '7' => .github,
            '8' => .toggl,
            '9' => .settings,
            else => null,
        };
    }

    pub fn fromIndex(index: usize) ?SidebarItem {
        const items = [_]SidebarItem{
            .inbox, .today, .upcoming, .anytime, .completed,
            .review, .github, .toggl, .settings,
        };
        if (index < items.len) {
            return items[index];
        }
        return null;
    }

    pub fn toIndex(self: SidebarItem) usize {
        return switch (self) {
            .inbox => 0,
            .today => 1,
            .upcoming => 2,
            .anytime => 3,
            .completed => 4,
            .review => 5,
            .github => 6,
            .toggl => 7,
            .settings => 8,
        };
    }

    pub const count = 9;
};

/// Focus areas in the UI
pub const FocusArea = enum {
    sidebar,
    list,
    detail,

    pub fn next(self: FocusArea) FocusArea {
        return switch (self) {
            .sidebar => .list,
            .list => .detail,
            .detail => .sidebar,
        };
    }

    pub fn prev(self: FocusArea) FocusArea {
        return switch (self) {
            .sidebar => .detail,
            .list => .sidebar,
            .detail => .list,
        };
    }
};

/// Application modes
pub const AppMode = enum {
    normal,
    input,
    task_form,
    confirm,
    settings,
    help,
};

/// Current view being displayed
pub const CurrentView = enum {
    inbox,
    today,
    upcoming,
    anytime,
    completed,
    project,
    tag,
    review,
    github,
    toggl,
    settings,

    pub fn fromSidebarItem(item: SidebarItem) CurrentView {
        return switch (item) {
            .inbox => .inbox,
            .today => .today,
            .upcoming => .upcoming,
            .anytime => .anytime,
            .completed => .completed,
            .review => .review,
            .github => .github,
            .toggl => .toggl,
            .settings => .settings,
        };
    }

    pub fn toSidebarItem(self: CurrentView) ?SidebarItem {
        return switch (self) {
            .inbox => .inbox,
            .today => .today,
            .upcoming => .upcoming,
            .anytime => .anytime,
            .completed => .completed,
            .review => .review,
            .github => .github,
            .toggl => .toggl,
            .settings => .settings,
            .project, .tag => null,
        };
    }
};
