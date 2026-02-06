const std = @import("std");
const vaxis = @import("vaxis");

const App = @import("../app.zig").App;
const AppMode = @import("../ui/theme.zig").AppMode;
const FocusArea = @import("../ui/theme.zig").FocusArea;
const CurrentView = @import("../ui/theme.zig").CurrentView;
const SidebarItem = @import("../ui/theme.zig").SidebarItem;
const TaskPriority = @import("../models/task.zig").TaskPriority;

pub const KeyEvent = vaxis.Key;

/// Handle key events and return false to quit
pub fn handleKeyEvent(app: *App, key: KeyEvent) bool {
    // Clear notifications on any keypress
    app.clearNotification();

    // Handle based on current mode
    return switch (app.mode) {
        .normal => handleNormalMode(app, key),
        .task_form => handleTaskFormMode(app, key),
        .confirm => handleConfirmMode(app, key),
        .settings => handleSettingsMode(app, key),
        .help => handleHelpMode(app, key),
        .input => handleInputMode(app, key),
    };
}

fn handleNormalMode(app: *App, key: KeyEvent) bool {
    // Quit
    if (key.matches('q', .{})) {
        return false;
    }

    // Help toggle
    if (key.matches('?', .{})) {
        app.toggleHelp();
        return true;
    }

    // View shortcuts (1-9)
    if (key.codepoint >= '1' and key.codepoint <= '9') {
        if (SidebarItem.fromShortcut(@intCast(key.codepoint))) |item| {
            app.navigateToView(CurrentView.fromSidebarItem(item));
        }
        return true;
    }

    // Focus navigation
    if (key.matches('\t', .{})) {
        app.focus = app.focus.next();
        return true;
    }

    if (key.matches('\t', .{ .shift = true })) {
        app.focus = app.focus.prev();
        return true;
    }

    // Handle based on focus area
    switch (app.focus) {
        .sidebar => return handleSidebarKeys(app, key),
        .list => return handleListKeys(app, key),
        .detail => return handleDetailKeys(app, key),
    }
}

fn handleSidebarKeys(app: *App, key: KeyEvent) bool {
    // Navigation
    if (key.matches('j', .{}) or key.matches(vaxis.Key.down, .{})) {
        app.sidebar_state.selectNext();
        return true;
    }

    if (key.matches('k', .{}) or key.matches(vaxis.Key.up, .{})) {
        app.sidebar_state.selectPrevious();
        return true;
    }

    if (key.matches('g', .{})) {
        app.sidebar_state.selectFirst();
        return true;
    }

    if (key.matches('G', .{ .shift = true })) {
        app.sidebar_state.selectLast();
        return true;
    }

    // Move to list
    if (key.matches('l', .{}) or key.matches(vaxis.Key.right, .{})) {
        app.focus = .list;
        return true;
    }

    // Select item
    if (key.matches(vaxis.Key.enter, .{})) {
        if (app.sidebar_state.in_project_section) {
            if (app.sidebar_state.selected_project) |pid| {
                app.navigateToProject(pid);
            }
        } else {
            app.navigateToView(CurrentView.fromSidebarItem(app.sidebar_state.selected_item));
        }
        app.focus = .list;
        return true;
    }

    // New task
    if (key.matches('n', .{})) {
        app.newTask() catch {};
        return true;
    }

    // Refresh
    if (key.matches('r', .{})) {
        app.loadData() catch {};
        return true;
    }

    return true;
}

fn handleListKeys(app: *App, key: KeyEvent) bool {
    const view = app.currentTaskView();

    // Navigation
    if (key.matches('j', .{}) or key.matches(vaxis.Key.down, .{})) {
        view.selectNext();
        return true;
    }

    if (key.matches('k', .{}) or key.matches(vaxis.Key.up, .{})) {
        view.selectPrevious();
        return true;
    }

    if (key.matches('g', .{})) {
        view.selectFirst();
        return true;
    }

    if (key.matches('G', .{ .shift = true })) {
        view.selectLast();
        return true;
    }

    // Focus movement
    if (key.matches('h', .{}) or key.matches(vaxis.Key.left, .{})) {
        app.focus = .sidebar;
        return true;
    }

    if (key.matches('l', .{}) or key.matches(vaxis.Key.right, .{})) {
        app.focus = .detail;
        return true;
    }

    // Actions
    if (key.matches(' ', .{})) {
        app.toggleTaskComplete() catch {};
        return true;
    }

    if (key.matches('n', .{})) {
        app.newTask() catch {};
        return true;
    }

    if (key.matches('e', .{})) {
        app.editTask() catch {};
        return true;
    }

    if (key.matches('d', .{})) {
        app.confirmDeleteTask();
        return true;
    }

    if (key.matches('o', .{})) {
        app.openTaskUrl() catch {};
        return true;
    }

    // Priority shortcuts (Alt+0-3)
    if (key.matches('0', .{ .alt = true })) {
        app.setTaskPriority(.none) catch {};
        return true;
    }
    if (key.matches('1', .{ .alt = true })) {
        app.setTaskPriority(.low) catch {};
        return true;
    }
    if (key.matches('2', .{ .alt = true })) {
        app.setTaskPriority(.medium) catch {};
        return true;
    }
    if (key.matches('3', .{ .alt = true })) {
        app.setTaskPriority(.high) catch {};
        return true;
    }

    // Refresh
    if (key.matches('r', .{})) {
        app.loadData() catch {};
        return true;
    }

    return true;
}

fn handleDetailKeys(app: *App, key: KeyEvent) bool {
    // Focus movement
    if (key.matches('h', .{}) or key.matches(vaxis.Key.left, .{})) {
        app.focus = .list;
        return true;
    }

    // Actions on selected task
    if (key.matches(' ', .{})) {
        app.toggleTaskComplete() catch {};
        return true;
    }

    if (key.matches('e', .{})) {
        app.editTask() catch {};
        return true;
    }

    if (key.matches('o', .{})) {
        app.openTaskUrl() catch {};
        return true;
    }

    return true;
}

fn handleTaskFormMode(app: *App, key: KeyEvent) bool {
    if (app.task_form_state == null) {
        app.mode = .normal;
        return true;
    }

    var form = &app.task_form_state.?;

    // Cancel
    if (key.matches(vaxis.Key.escape, .{})) {
        app.cancelTaskForm();
        return true;
    }

    // Save
    if (key.matches(vaxis.Key.enter, .{})) {
        // For text fields, Enter moves to next field
        // For select fields or last field, save
        switch (form.current_field) {
            .title, .notes, .due_date => {
                form.nextField();
            },
            else => {
                app.saveTask() catch |err| {
                    app.notification = @import("../ui/components/modal.zig").NotificationModal.err(@errorName(err));
                };
            },
        }
        return true;
    }

    // Field navigation
    if (key.matches('\t', .{})) {
        form.nextField();
        return true;
    }

    if (key.matches('\t', .{ .shift = true })) {
        form.prevField();
        return true;
    }

    // Cycle select fields
    if (key.matches(' ', .{})) {
        form.cycleCurrentField();
        return true;
    }

    // Text input
    switch (form.current_field) {
        .title, .notes, .due_date => {
            // Cursor movement
            if (key.matches(vaxis.Key.left, .{})) {
                form.moveCursorLeft();
                return true;
            }
            if (key.matches(vaxis.Key.right, .{})) {
                form.moveCursorRight();
                return true;
            }
            if (key.matches(vaxis.Key.home, .{})) {
                form.moveCursorStart();
                return true;
            }
            if (key.matches(vaxis.Key.end, .{})) {
                form.moveCursorEnd();
                return true;
            }

            // Deletion
            if (key.matches(vaxis.Key.backspace, .{})) {
                form.backspace();
                return true;
            }
            if (key.matches(vaxis.Key.delete, .{})) {
                form.delete();
                return true;
            }

            // Character input
            if (key.codepoint >= 32 and key.codepoint < 127) {
                form.insertChar(@intCast(key.codepoint)) catch {};
                return true;
            }
        },
        else => {},
    }

    return true;
}

fn handleConfirmMode(app: *App, key: KeyEvent) bool {
    if (app.confirm_modal == null) {
        app.mode = .normal;
        return true;
    }

    var cm = &app.confirm_modal.?;

    // Cancel
    if (key.matches(vaxis.Key.escape, .{}) or key.matches('n', .{})) {
        app.confirm_modal = null;
        app.mode = .normal;
        return true;
    }

    // Confirm
    if (key.matches(vaxis.Key.enter, .{})) {
        if (cm.selected_confirm) {
            app.deleteTask() catch {};
        } else {
            app.confirm_modal = null;
            app.mode = .normal;
        }
        return true;
    }

    // Toggle selection
    if (key.matches('\t', .{}) or key.matches('h', .{}) or key.matches('l', .{})) {
        cm.toggle();
        return true;
    }

    if (key.matches('y', .{})) {
        app.deleteTask() catch {};
        return true;
    }

    return true;
}

fn handleSettingsMode(app: *App, key: KeyEvent) bool {
    if (app.settings_view == null) {
        app.mode = .normal;
        return true;
    }

    var sv = &app.settings_view.?;

    // Cancel/close
    if (key.matches(vaxis.Key.escape, .{})) {
        if (sv.editing) {
            sv.stopEditing();
        } else {
            app.closeSettings();
        }
        return true;
    }

    if (sv.editing) {
        // Text input mode
        if (key.matches(vaxis.Key.enter, .{})) {
            sv.stopEditing();
            return true;
        }

        if (key.matches(vaxis.Key.backspace, .{})) {
            sv.backspace();
            return true;
        }

        if (key.matches(vaxis.Key.left, .{})) {
            sv.moveCursorLeft();
            return true;
        }

        if (key.matches(vaxis.Key.right, .{})) {
            sv.moveCursorRight();
            return true;
        }

        if (key.codepoint >= 32 and key.codepoint < 127) {
            sv.insertChar(@intCast(key.codepoint)) catch {};
            return true;
        }
    } else {
        // Navigation mode
        if (key.matches('j', .{}) or key.matches(vaxis.Key.down, .{})) {
            sv.selectNext();
            return true;
        }

        if (key.matches('k', .{}) or key.matches(vaxis.Key.up, .{})) {
            sv.selectPrevious();
            return true;
        }

        if (key.matches(vaxis.Key.enter, .{})) {
            sv.startEditing();
            return true;
        }

        if (key.matches('s', .{})) {
            app.saveSettings() catch {};
            return true;
        }

        if (key.matches('q', .{})) {
            app.closeSettings();
            return true;
        }
    }

    return true;
}

fn handleHelpMode(app: *App, key: KeyEvent) bool {
    // Any key closes help
    _ = key;
    app.show_help = false;
    app.mode = .normal;
    return true;
}

fn handleInputMode(app: *App, key: KeyEvent) bool {
    // Generic input mode (not currently used)
    if (key.matches(vaxis.Key.escape, .{})) {
        app.mode = .normal;
    }
    return true;
}
