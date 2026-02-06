# Experiment

This is a part Claude Code experiment, proting the https://github.com/pichichi91/phitodo into different languages:
* https://github.com/serebrov/phitodo-rust - rust
* https://github.com/serebrov/phitodo-lisp - common lisp
* https://github.com/serebrov/phitodo-go - go
* https://github.com/serebrov/phitodo-python - python
* https://github.com/serebrov/phitodo-ocaml - ocaml
* https://github.com/serebrov/phitodo-zig - zig

Overall, it worked the best for Rust, the app was built relatively quickly and without much of issues.
Go and python are fine (had some issues, but mostly worked).
Zig and Ocaml were the hardest (lots of issues, not working properly even after rounds of fixes).

# phitodo-tui

A terminal user interface (TUI) for phitodo, sharing the same SQLite database as the desktop app.

## Features

- Task management (create, edit, complete, delete)
- Project filtering
- Multiple views: Inbox, Today, Upcoming, Anytime, Completed
- Vim-style keyboard navigation
- Keyboard-driven interface

## Requirements

- Zig 0.14.0+
- SQLite3 (system library)

## Building

```bash
zig build
```

## Running

```bash
zig build run
```

Or after building:

```bash
./zig-out/bin/phitodo-tui-zig
```

## License

MIT
