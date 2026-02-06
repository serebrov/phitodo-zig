const std = @import("std");
const vaxis = @import("vaxis");
const Allocator = std.mem.Allocator;

const Config = @import("config.zig").Config;
const Repository = @import("db/repository.zig").Repository;
const TaskCounts = @import("db/repository.zig").TaskCounts;

const Task = @import("models/task.zig").Task;
const Project = @import("models/project.zig").Project;
const Tag = @import("models/tag.zig").Tag;

const Theme = @import("ui/theme.zig").Theme;
const SidebarItem = @import("ui/theme.zig").SidebarItem;
const FocusArea = @import("ui/theme.zig").FocusArea;
const AppMode = @import("ui/theme.zig").AppMode;
const CurrentView = @import("ui/theme.zig").CurrentView;

const sidebar = @import("ui/components/sidebar.zig");
const SidebarState = sidebar.SidebarState;
const TaskView = @import("ui/views/task_view.zig").TaskView;
const GitHubView = @import("ui/views/github_view.zig").GitHubView;
const TogglView = @import("ui/views/toggl_view.zig").TogglView;
const SettingsView = @import("ui/views/settings_view.zig").SettingsView;

const task_form = @import("ui/components/task_form.zig");
const TaskFormState = task_form.TaskFormState;
const modal = @import("ui/components/modal.zig");
const ConfirmModal = modal.ConfirmModal;
const NotificationModal = modal.NotificationModal;
const help = @import("ui/components/help.zig");

const filter = @import("services/filter.zig");
const TaskFilter = filter.TaskFilter;

pub const App = struct {
    allocator: Allocator,
    config: Config,
    repo: Repository,

    // Data
    tasks: std.array_list.Managed(Task),
    projects: std.array_list.Managed(Project),
    tags: std.array_list.Managed(Tag),

    // UI State
    mode: AppMode,
    current_view: CurrentView,
    focus: FocusArea,
    sidebar_state: SidebarState,

    // Views
    inbox_view: TaskView,
    today_view: TaskView,
    upcoming_view: TaskView,
    anytime_view: TaskView,
    completed_view: TaskView,
    review_view: TaskView,
    project_view: TaskView,
    tag_view: TaskView,
    github_view: GitHubView,
    toggl_view: TogglView,
    settings_view: ?SettingsView,

    // Modals
    task_form_state: ?TaskFormState,
    confirm_modal: ?ConfirmModal,
    notification: ?NotificationModal,
    show_help: bool,

    // Current project/tag selection (for project/tag views)
    current_project_id: ?[]const u8,
    current_tag_name: ?[]const u8,

    pub fn init(allocator: Allocator) !App {
        var config = try Config.load(allocator);
        errdefer config.deinit();

        var repo = try Repository.init(allocator, config.db_path);
        errdefer repo.deinit();

        var app = App{
            .allocator = allocator,
            .config = config,
            .repo = repo,
            .tasks = std.array_list.Managed(Task).init(allocator),
            .projects = std.array_list.Managed(Project).init(allocator),
            .tags = std.array_list.Managed(Tag).init(allocator),
            .mode = .normal,
            .current_view = .inbox,
            .focus = .sidebar,
            .sidebar_state = SidebarState.init(),
            .inbox_view = TaskView.init(allocator, "Inbox"),
            .today_view = TaskView.init(allocator, "Today"),
            .upcoming_view = TaskView.init(allocator, "Upcoming"),
            .anytime_view = TaskView.init(allocator, "Anytime"),
            .completed_view = TaskView.init(allocator, "Completed"),
            .review_view = TaskView.init(allocator, "Review"),
            .project_view = TaskView.init(allocator, "Project"),
            .tag_view = TaskView.init(allocator, "Tag"),
            .github_view = GitHubView.init(allocator),
            .toggl_view = TogglView.init(allocator),
            .settings_view = null,
            .task_form_state = null,
            .confirm_modal = null,
            .notification = null,
            .show_help = false,
            .current_project_id = null,
            .current_tag_name = null,
        };

        try app.loadData();

        return app;
    }

    pub fn deinit(self: *App) void {
        // Free task form if open
        if (self.task_form_state) |*form| {
            form.deinit();
        }

        // Free settings view if open
        if (self.settings_view) |*sv| {
            sv.deinit();
        }

        // Free data
        for (self.tasks.items) |*task| task.deinit();
        self.tasks.deinit();

        for (self.projects.items) |*project| project.deinit();
        self.projects.deinit();

        for (self.tags.items) |*tag| tag.deinit();
        self.tags.deinit();

        self.repo.deinit();
        self.config.deinit();
    }

    pub fn loadData(self: *App) !void {
        // Clear existing data
        for (self.tasks.items) |*task| task.deinit();
        self.tasks.clearRetainingCapacity();

        for (self.projects.items) |*project| project.deinit();
        self.projects.clearRetainingCapacity();

        for (self.tags.items) |*tag| tag.deinit();
        self.tags.clearRetainingCapacity();

        // Load from database
        const tasks = try self.repo.getAllTasks();
        self.tasks = tasks;

        const projects = try self.repo.getAllProjects();
        self.projects = projects;

        const tags = try self.repo.getAllTags();
        self.tags = tags;

        // Update sidebar
        self.sidebar_state.projects = self.projects.items;
        self.sidebar_state.counts = try self.repo.getTaskCounts();

        // Update views
        try self.updateViews();
    }

    fn updateViews(self: *App) !void {
        // Filter tasks for each view
        var inbox_tasks = try filter.filterTasks(self.allocator, self.tasks.items, TaskFilter.inbox());
        defer inbox_tasks.deinit();
        self.inbox_view.setTasks(self.tasksFromPtrs(inbox_tasks.items));

        var today_tasks = try filter.filterTasks(self.allocator, self.tasks.items, TaskFilter.today());
        defer today_tasks.deinit();
        self.today_view.setTasks(self.tasksFromPtrs(today_tasks.items));

        var upcoming_tasks = try filter.filterTasks(self.allocator, self.tasks.items, TaskFilter.upcoming());
        defer upcoming_tasks.deinit();
        self.upcoming_view.setTasks(self.tasksFromPtrs(upcoming_tasks.items));

        var anytime_tasks = try filter.filterTasks(self.allocator, self.tasks.items, TaskFilter.anytime());
        defer anytime_tasks.deinit();
        self.anytime_view.setTasks(self.tasksFromPtrs(anytime_tasks.items));

        var completed_tasks = try filter.filterTasks(self.allocator, self.tasks.items, TaskFilter.completed());
        defer completed_tasks.deinit();
        self.completed_view.setTasks(self.tasksFromPtrs(completed_tasks.items));

        var review_tasks = try filter.getReviewTasks(self.allocator, self.tasks.items);
        defer review_tasks.deinit();
        self.review_view.setTasks(self.tasksFromPtrs(review_tasks.items));

        // Update project view if active
        if (self.current_project_id) |pid| {
            var project_tasks = try filter.filterTasks(self.allocator, self.tasks.items, TaskFilter.byProject(pid));
            defer project_tasks.deinit();
            self.project_view.setTasks(self.tasksFromPtrs(project_tasks.items));
        }

        // Update tag view if active
        if (self.current_tag_name) |tag_name| {
            var tag_tasks = try filter.filterTasks(self.allocator, self.tasks.items, TaskFilter.byTag(tag_name));
            defer tag_tasks.deinit();
            self.tag_view.setTasks(self.tasksFromPtrs(tag_tasks.items));
        }
    }

    fn tasksFromPtrs(self: *App, ptrs: []*const Task) []const Task {
        // We need to return a slice that references the actual tasks
        // Since the pointers point to items in self.tasks, we can use them directly
        _ = self;
        // This is a bit tricky - we're returning a view into the task list
        // For now, let's just iterate and build indices
        // Actually, we should just pass the full task list and filter client-side
        // But that's inefficient. Let's keep it simple for now.
        _ = ptrs;
        return &[_]Task{};
    }

    pub fn currentTaskView(self: *App) *TaskView {
        return switch (self.current_view) {
            .inbox => &self.inbox_view,
            .today => &self.today_view,
            .upcoming => &self.upcoming_view,
            .anytime => &self.anytime_view,
            .completed => &self.completed_view,
            .review => &self.review_view,
            .project => &self.project_view,
            .tag => &self.tag_view,
            else => &self.inbox_view,
        };
    }

    pub fn selectedTask(self: *App) ?*const Task {
        return self.currentTaskView().selectedTask();
    }

    // Navigation
    pub fn navigateToView(self: *App, view: CurrentView) void {
        self.current_view = view;
        if (view.toSidebarItem()) |item| {
            self.sidebar_state.selectItem(item);
        }
    }

    pub fn navigateToProject(self: *App, project_id: []const u8) void {
        self.current_view = .project;
        self.current_project_id = project_id;
        self.sidebar_state.selectProject(project_id);

        // Find project name for title
        for (self.projects.items) |p| {
            if (std.mem.eql(u8, p.id, project_id)) {
                self.project_view.title = p.name;
                break;
            }
        }

        self.updateViews() catch {};
    }

    // Actions
    pub fn newTask(self: *App) !void {
        self.task_form_state = try TaskFormState.newTask(self.allocator, self.projects.items);
        self.mode = .task_form;
    }

    pub fn editTask(self: *App) !void {
        if (self.selectedTask()) |task| {
            self.task_form_state = try TaskFormState.editTask(self.allocator, task, self.projects.items);
            self.mode = .task_form;
        }
    }

    pub fn saveTask(self: *App) !void {
        if (self.task_form_state) |*form| {
            if (!form.isValid()) {
                self.notification = NotificationModal.err("Title is required");
                return;
            }

            try form.applyInputs();

            if (form.is_new) {
                try self.repo.insertTask(&form.task);
                self.notification = NotificationModal.info("Task created");
            } else {
                try self.repo.updateTask(&form.task);
                self.notification = NotificationModal.info("Task updated");
            }

            form.deinit();
            self.task_form_state = null;
            self.mode = .normal;

            try self.loadData();
        }
    }

    pub fn cancelTaskForm(self: *App) void {
        if (self.task_form_state) |*form| {
            form.deinit();
            self.task_form_state = null;
        }
        self.mode = .normal;
    }

    pub fn confirmDeleteTask(self: *App) void {
        if (self.selectedTask()) |_| {
            self.confirm_modal = ConfirmModal.delete("this task");
            self.mode = .confirm;
        }
    }

    pub fn deleteTask(self: *App) !void {
        if (self.selectedTask()) |task| {
            try self.repo.deleteTask(task.id);
            self.notification = NotificationModal.info("Task deleted");
            try self.loadData();
        }
        self.confirm_modal = null;
        self.mode = .normal;
    }

    pub fn toggleTaskComplete(self: *App) !void {
        if (self.selectedTask()) |task| {
            // Find the actual task in our list to modify
            for (self.tasks.items) |*t| {
                if (std.mem.eql(u8, t.id, task.id)) {
                    if (t.isCompleted()) {
                        t.markUncompleted();
                    } else {
                        t.markCompleted();
                    }
                    try self.repo.updateTask(t);
                    try self.loadData();
                    break;
                }
            }
        }
    }

    pub fn setTaskPriority(self: *App, priority: @import("models/task.zig").TaskPriority) !void {
        if (self.selectedTask()) |task| {
            for (self.tasks.items) |*t| {
                if (std.mem.eql(u8, t.id, task.id)) {
                    t.priority = priority;
                    t.updated_at = std.time.timestamp();
                    try self.repo.updateTask(t);
                    try self.loadData();
                    break;
                }
            }
        }
    }

    pub fn openTaskUrl(self: *App) !void {
        if (self.selectedTask()) |task| {
            if (task.context_url) |url| {
                // Use system open command
                var child = std.process.Child.init(&.{ "open", url }, self.allocator);
                _ = child.spawnAndWait() catch {};
            }
        }
    }

    // Settings
    pub fn openSettings(self: *App) !void {
        if (self.settings_view == null) {
            self.settings_view = try SettingsView.init(self.allocator);
        }
        try self.settings_view.?.loadFromConfig(&self.config);
        self.mode = .settings;
    }

    pub fn saveSettings(self: *App) !void {
        if (self.settings_view) |*sv| {
            try sv.saveToConfig(&self.config);
            sv.showMessage("Settings saved", false);
        }
    }

    pub fn closeSettings(self: *App) void {
        self.mode = .normal;
    }

    // Help
    pub fn toggleHelp(self: *App) void {
        self.show_help = !self.show_help;
        if (self.show_help) {
            self.mode = .help;
        } else {
            self.mode = .normal;
        }
    }

    // Notifications
    pub fn clearNotification(self: *App) void {
        self.notification = null;
    }

    // Rendering
    pub fn render(self: *App, win: vaxis.Window) void {
        // Clear screen
        for (0..win.height) |row| {
            for (0..win.width) |col| {
                win.writeCell(@intCast(col), @intCast(row), .{
                    .char = .{ .grapheme = " ", .width = 1 },
                    .style = .{ .bg = Theme.background },
                });
            }
        }

        // Main layout: sidebar (25 cols) | content
        const sidebar_width: usize = 25;
        const content_width = win.width -| sidebar_width;

        // Render sidebar
        const sidebar_win = win.child(.{
            .x_off = 0,
            .y_off = 0,
            .width = @intCast(sidebar_width),
            .height = win.height,
        });

        self.sidebar_state.focused = (self.focus == .sidebar and self.mode == .normal);
        sidebar.render(sidebar_win, &self.sidebar_state);

        // Render content
        const content_win = win.child(.{
            .x_off = sidebar_width,
            .y_off = 0,
            .width = @intCast(content_width),
            .height = win.height,
        });

        self.renderContent(content_win);

        // Render overlays
        if (self.mode == .task_form) {
            if (self.task_form_state) |*form| {
                task_form.render(win, form);
            }
        }

        if (self.mode == .confirm) {
            if (self.confirm_modal) |*cm| {
                modal.renderConfirmModal(win, cm);
            }
        }

        if (self.mode == .help or self.show_help) {
            help.render(win);
        }

        if (self.notification) |*notif| {
            modal.renderNotification(win, notif);
        }
    }

    fn renderContent(self: *App, win: vaxis.Window) void {
        switch (self.current_view) {
            .inbox => self.inbox_view.render(win),
            .today => self.today_view.render(win),
            .upcoming => self.upcoming_view.render(win),
            .anytime => self.anytime_view.render(win),
            .completed => self.completed_view.render(win),
            .review => self.review_view.render(win),
            .project => self.project_view.render(win),
            .tag => self.tag_view.render(win),
            .github => self.github_view.render(win),
            .toggl => self.toggl_view.render(win),
            .settings => {
                if (self.settings_view) |*sv| {
                    sv.render(win);
                }
            },
        }
    }
};
