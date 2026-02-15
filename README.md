# work-timer

A task timer controlled by your AI agent. You talk, it tracks.

No buttons. No apps to switch to. Just tell your AI what you're working on and how long you think it'll take. It starts the timer, shows a countdown in your macOS menu bar, and logs estimate vs actual when you're done.

## Why

Every time tracker requires you to stop what you're doing, open an app, click buttons, type a task name. That friction means you don't use it.

This timer has zero friction because **you never touch it**. Your AI agent writes a file. A native menu bar app reads it. That's it.

## How It Works

```
You: "I'm starting the auth refactor, estimate 2 hours"
AI:  writes current.txt -> menu bar shows 🔴120:00
You: (work for 90 minutes)
You: "done"
AI:  reads elapsed time, logs [est 2h / actual 1h30m], clears timer
```

The menu bar shows `🔴45:32` when running, `⚪` when idle. Click it to see the task name, project, and elapsed vs estimate.

## Setup

### 1. Build the menu bar app

```bash
git clone https://github.com/lout33/work-timer
cd work-timer
swiftc -o WorkTimer/WorkTimer -framework Cocoa WorkTimer/WorkTimer.swift
```

### 2. Run it

```bash
./WorkTimer/WorkTimer &
```

To auto-start on login: System Settings > General > Login Items > add `WorkTimer`.

### 3. Connect to your AI agent

The timer is controlled through a single file: `current.txt`

**Start a timer:**
```bash
echo "project|$(date +%s)|$(($(date +%s) + 2700))|45|Task Name|60" > current.txt
```

Format: `project|start_epoch|end_epoch|duration_min|task_name|estimate_min`

**Stop a timer:**
```bash
rm current.txt
```

The menu bar app polls `current.txt` every second. No IPC, no sockets, no API.

### Agent prompt

Add this to your AI agent's instructions:

```
When the user says they're starting a task:
1. Write to ~/work-timer/current.txt: "project|START_EPOCH|END_EPOCH|DURATION|TASK_NAME|ESTIMATE"
2. Menu bar will show countdown automatically

When the user says they're done or wants to stop:
1. Read current.txt to get elapsed time
2. Log to log.md: "- HH:MM-HH:MM Task Name (project) [est Xh / actual Ym] done"
3. Delete current.txt

The user never interacts with the timer directly. You control it.
```

## CLI (Optional)

For when you want to start a timer without your AI:

```bash
# Add alias
echo 'alias work="~/work-timer/work.sh"' >> ~/.zshrc

# Usage
work                              # Interactive: asks task name + estimate
work 45 myproject "Build feature" # 45m timer with task name
work stop                         # Stop current timer
work status                       # Check current state
work today                        # Total minutes tracked today
```

## Log Format

```markdown
## 2026-02-15

- 09:00-10:32 Auth refactor (backend) [est 2h / actual 1h32m] done
- 10:45-11:15 Code review (backend) [est 30m / actual 30m] done
- 14:00-14:22 Fix deploy script (infra) [est 1h / actual 22m] stopped
```

Designed to be read by AI agents for productivity analysis.

## File Protocol

| File | Purpose |
|------|---------|
| `current.txt` | Active timer state. Exists = timer running. Delete = stop. |
| `log.md` | Append-only history. One entry per completed timer. |
| `WorkTimer/WorkTimer.swift` | Native macOS menu bar app (reads current.txt) |
| `work.sh` | Optional CLI for manual timer control |

## Requirements

- macOS 14+
- Swift 5.10+ (comes with Xcode Command Line Tools)
- An AI coding agent (Claude Code, Cursor, Copilot, etc.)

## The Idea

Your AI agent already knows what you're working on. It's in the conversation. Why should you have to tell a separate app the same thing?

This makes the AI agent the interface for time tracking. The timer becomes invisible infrastructure.

## License

MIT
