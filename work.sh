#!/bin/bash

TRACKER_DIR="$(dirname "$0")"
CURRENT_FILE="$TRACKER_DIR/current.txt"
PID_FILE="$TRACKER_DIR/timer.pid"
LOG_FILE="$TRACKER_DIR/log.md"
NOW_FILE="${WORK_TIMER_NOW_FILE:-}"
DEFAULT_DURATION=45
DEFAULT_PROJECT="work"

expand_project() {
    case "$1" in
        soc|society) echo "society" ;;
        l4|life4) echo "life4" ;;
        o1|o1visa) echo "o1visa" ;;
        cc|content) echo "content" ;;
        "") echo "$DEFAULT_PROJECT" ;;
        *) echo "$1" ;;
    esac
}

sound_start() {
    afplay /System/Library/Sounds/Purr.aiff &
}

sound_complete() {
    afplay /System/Library/Sounds/Hero.aiff &
}

notify() {
    osascript -e "display notification \"$1\" with title \"Work Timer\""
}

pick_task_name() {
    local default_name="${1:-}"
    local result=$(osascript -e "display dialog \"What are you working on?\" default answer \"$default_name\" with title \"Work Timer\" buttons {\"Cancel\", \"Start\"} default button \"Start\"" 2>/dev/null)
    if [[ "$result" == *"Start"* ]]; then
        echo "$result" | sed 's/.*text returned://' | tr -d '\n'
    else
        echo ""
    fi
}

pick_estimate() {
    local result=$(osascript -e 'display dialog "Estimate (minutes):" default answer "45" with title "Work Timer" buttons {"Cancel", "Start"} default button "Start"' 2>/dev/null)
    if [[ "$result" == *"Start"* ]]; then
        local mins=$(echo "$result" | sed 's/.*text returned://' | tr -d '[:space:]')
        if [[ "$mins" =~ ^[0-9]+$ ]] && [[ "$mins" -gt 0 ]]; then
            echo "$mins"
        else
            echo 0
        fi
    else
        echo 0
    fi
}

pick_duration() {
    local result=$(osascript -e 'display dialog "Work duration:" buttons {"15m", "30m", "45m", "60m"} default button "45m" with title "Work Timer"' 2>/dev/null)
    if [[ "$result" == *"15m"* ]]; then echo 15
    elif [[ "$result" == *"30m"* ]]; then echo 30
    elif [[ "$result" == *"45m"* ]]; then echo 45
    elif [[ "$result" == *"60m"* ]]; then echo 60
    else echo 0
    fi
}

custom_duration() {
    local result=$(osascript -e 'display dialog "Minutes:" default answer "45" with title "Work Timer" buttons {"Cancel", "Start"} default button "Start"' 2>/dev/null)
    if [[ "$result" == *"Start"* ]]; then
        local mins=$(echo "$result" | sed 's/.*text returned://' | tr -d '[:space:]')
        if [[ "$mins" =~ ^[0-9]+$ ]] && [[ "$mins" -gt 0 ]]; then
            echo "$mins"
        else
            echo 0
        fi
    else
        echo 0
    fi
}

kill_timer() {
    if [[ -f "$PID_FILE" ]]; then
        local old_pid=$(cat "$PID_FILE")
        kill "$old_pid" 2>/dev/null
        rm -f "$PID_FILE"
    fi
}

format_duration() {
    local mins=$1
    if [[ $mins -ge 60 ]]; then
        local h=$((mins / 60))
        local m=$((mins % 60))
        if [[ $m -eq 0 ]]; then
            echo "${h}h"
        else
            echo "${h}h${m}m"
        fi
    else
        echo "${mins}m"
    fi
}

update_now_md() {
    local task_name="$1"
    local estimate="$2"
    local actual="$3"

    if [[ -z "$task_name" || ! -f "$NOW_FILE" ]]; then
        return
    fi

    local actual_fmt=$(format_duration "$actual")
    local escaped_task=$(echo "$task_name" | sed 's/[]\/$*.^[]/\\&/g')

    if grep -q "\- \[.\] .*${escaped_task}.*\[.*\/.*\]" "$NOW_FILE" 2>/dev/null; then
        sed -i '' "s|\(\- \[.\] .*${escaped_task}.*\)\[.*/ \]|\1[$(format_duration "$estimate") / ${actual_fmt}]|" "$NOW_FILE"
    fi
}

start_work() {
    local duration="${1:-$DEFAULT_DURATION}"
    local project="${2:-$DEFAULT_PROJECT}"
    local task_name="${3:-}"
    local estimate="${4:-$duration}"
    project=$(expand_project "$project")
    local start_time=$(date +%s)
    local end_time=$((start_time + duration * 60))

    kill_timer

    echo "$project|$start_time|$end_time|$duration|$task_name|$estimate" > "$CURRENT_FILE"

    sound_start
    local msg="${duration}m"
    [[ -n "$task_name" ]] && msg="$task_name (${duration}m)"
    [[ "$project" != "$DEFAULT_PROJECT" && -z "$task_name" ]] && msg="${duration}m ($project)"
    notify "$msg"

    (
        sleep $((duration * 60))
        if [[ -f "$CURRENT_FILE" ]]; then
            "$TRACKER_DIR/work.sh" complete
        fi
    ) &
    echo $! > "$PID_FILE"
    disown
}

stop_work() {
    local mode="${1:-manual}"

    if [[ ! -f "$CURRENT_FILE" ]]; then
        return
    fi

    IFS='|' read -r project start_time end_time duration task_name estimate < "$CURRENT_FILE"
    local now=$(date +%s)
    local elapsed=$(( (now - start_time) / 60 ))
    [[ $elapsed -lt 1 && $mode != "complete" ]] && elapsed=1
    local start_formatted=$(date -r $start_time '+%H:%M')
    local end_formatted=$(date '+%H:%M')
    local today=$(date '+%Y-%m-%d')
    local est_fmt=$(format_duration "${estimate:-$duration}")
    local actual_fmt=$(format_duration "$elapsed")

    if ! grep -q "## $today" "$LOG_FILE" 2>/dev/null; then
        echo -e "\n## $today\n" >> "$LOG_FILE"
    fi

    local task_label="$project"
    [[ -n "$task_name" ]] && task_label="$task_name ($project)"

    if [[ "$mode" == "complete" ]]; then
        echo "- $start_formatted-$end_formatted $task_label [est $est_fmt / actual ${actual_fmt}] done" >> "$LOG_FILE"
    else
        echo "- $start_formatted-$end_formatted $task_label [est $est_fmt / actual ${actual_fmt}] stopped" >> "$LOG_FILE"
    fi

    update_now_md "$task_name" "${estimate:-$duration}" "$elapsed"

    rm -f "$CURRENT_FILE"
    rm -f "$PID_FILE"
    sound_complete

    local dialog_msg="Done! ${actual_fmt}"
    [[ -n "$task_name" ]] && dialog_msg="$task_name: ${actual_fmt} (est: ${est_fmt})"

    local response=$(osascript -e "display dialog \"$dialog_msg\" with title \"Work Timer\" buttons {\"Done\", \"+${duration}m\", \"New Task\"} default button 1" 2>/dev/null)

    if [[ "$response" == *"+${duration}m"* ]]; then
        start_work "$duration" "$project" "$task_name" "$estimate"
    elif [[ "$response" == *"New Task"* ]]; then
        interactive_start
    fi
}

interactive_start() {
    local task_name=$(pick_task_name)
    if [[ -z "$task_name" ]]; then
        return
    fi

    local estimate=$(pick_estimate)
    if [[ "$estimate" -eq 0 ]]; then
        return
    fi

    start_work "$estimate" "$DEFAULT_PROJECT" "$task_name" "$estimate"
}

toggle() {
    if [[ -f "$CURRENT_FILE" ]]; then
        stop_work "manual"
    else
        interactive_start
    fi
}

status() {
    if [[ -f "$CURRENT_FILE" ]]; then
        IFS='|' read -r project start_time end_time duration task_name estimate < "$CURRENT_FILE"
        local now=$(date +%s)
        local remaining=$(( (end_time - now) / 60 ))
        local elapsed=$(( (now - start_time) / 60 ))
        echo "working|$remaining|$elapsed|$duration|$project|$task_name|$estimate"
    else
        echo "idle"
    fi
}

today_total() {
    local today=$(date '+%Y-%m-%d')
    local total=0
    if [[ -f "$LOG_FILE" ]] && grep -q "## $today" "$LOG_FILE"; then
        while IFS= read -r line; do
            if [[ "$line" =~ actual\ ([0-9]+)m ]]; then
                total=$((total + BASH_REMATCH[1]))
            elif [[ "$line" =~ actual\ ([0-9]+)h([0-9]+)m ]]; then
                total=$((total + BASH_REMATCH[1] * 60 + BASH_REMATCH[2]))
            elif [[ "$line" =~ actual\ ([0-9]+)h\] ]]; then
                total=$((total + BASH_REMATCH[1] * 60))
            elif [[ "$line" =~ \(([0-9]+)m\) ]]; then
                total=$((total + BASH_REMATCH[1]))
            fi
        done < <(sed -n "/## $today/,/## [0-9]/p" "$LOG_FILE" | grep "^-")
    fi
    echo "$total"
}

case "${1:-toggle}" in
    toggle)
        toggle
        ;;
    start)
        if [[ ! -f "$CURRENT_FILE" ]]; then
            start_work "${2:-$DEFAULT_DURATION}" "${3:-$DEFAULT_PROJECT}" "${4:-}" "${5:-${2:-$DEFAULT_DURATION}}"
        fi
        ;;
    custom)
        if [[ ! -f "$CURRENT_FILE" ]]; then
            interactive_start
        fi
        ;;
    stop)
        stop_work "manual"
        ;;
    complete)
        stop_work "complete"
        ;;
    status)
        status
        ;;
    today)
        today_total
        ;;
    *)
        if [[ "${1}" =~ ^[0-9]+$ ]]; then
            if [[ ! -f "$CURRENT_FILE" ]]; then
                start_work "${1}" "${2:-$DEFAULT_PROJECT}" "${3:-}" "${4:-${1}}"
            fi
        else
            echo "Usage: work [toggle|start|stop|status|today|NUMBER] [project] [task] [estimate]"
            echo ""
            echo "  toggle                        - Interactive start (asks task + estimate), or stop"
            echo "  start [min] [proj] [task] [est] - Start timer"
            echo "  custom                        - Interactive start"
            echo "  stop                          - Stop current timer"
            echo "  NUMBER [proj] [task] [est]    - Quick start (e.g. work 30 society \"Fix auth\")"
            echo ""
            echo "  Examples:"
            echo "    work                         # Interactive: asks task name + estimate"
            echo "    work 45 life4 \"Build v2\"     # 45m, life4 project, task: Build v2"
            echo "    work 30 soc \"Fix sidebar\" 60 # 30m block, est: 60m total"
            echo ""
            echo "  Projects: society (soc), life4 (l4), o1visa (o1), content (cc)"
        fi
        ;;
esac
