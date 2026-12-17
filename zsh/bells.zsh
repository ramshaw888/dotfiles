SOUND_BLACKLIST=(
    'gs'
    'gl'
    'gd'
    '^ls(\s|$)'
    '^cd(\s|$)'
    '^pwd(\s|$)'
    '^echo(\s|$)'
    '^cat(\s|$)'
    '^which(\s|$)'
    '^whoami(\s|$)'
    '^date(\s|$)'
    '^clear(\s|$)'
    '^exit(\s|$)'
    '^history(\s|$)'
    '^ps(\s|$)'
    '^top(\s|$)'
    '^htop(\s|$)'
    '^vim?(\s|$)'
    '^nano(\s|$)'
    '^emacs(\s|$)'
)

_last_command=""

# Sounds are played by bellsd (bellsd.swift), one long-lived process, rather than an afplay
# per command: on macOS 15 every short-lived audio client leaves an output context running in
# coreaudiod forever, which grows it by GBs and makes audio stutter.
_BELLS_FIFO="${TMPDIR:-/tmp}/bellsd.fifo"
_BELLS_SRC="$HOME/.dotfiles/zsh/bellsd.swift"
_BELLS_BIN="$HOME/.cache/bellsd/bellsd"

# Builds bellsd if the binary is missing or older than its source, then runs it. A second
# instance exits straight away (it locks the FIFO), so racing shells are fine.
_bells_start() {
    if [[ ! -x $_BELLS_BIN || $_BELLS_SRC -nt $_BELLS_BIN ]]; then
        mkdir -p "${_BELLS_BIN:h}"
        swiftc -O "$_BELLS_SRC" -o "$_BELLS_BIN.$$" && mv "$_BELLS_BIN.$$" "$_BELLS_BIN" || return
    fi
    trap '' HUP
    exec "$_BELLS_BIN" "$_BELLS_FIFO"
}

# _bells_play <ok|fail>
_bells_play() {
    zmodload -F zsh/system b:sysopen 2>/dev/null
    local fd
    # nonblock: opening a FIFO nobody reads fails with ENXIO instead of hanging the prompt
    if [[ -p $_BELLS_FIFO ]] && sysopen -w -o nonblock -u fd "$_BELLS_FIFO" 2>/dev/null; then
        print -u $fd "$1"
        exec {fd}>&-
        return
    fi
    (_bells_start </dev/null >/dev/null 2>&1 &!)
    printf '\a'
}

preexec() {
    _last_command="$1"
}

precmd() {
    local exit_code=$?
    # Skip if no command was run
    [[ -z "$_last_command" ]] && return
    local cmd="$_last_command"
    _last_command=""
    # Ctrl-C'd commands (e.g. devstatus/dev-gen restarting a watcher) don't ring
    ((exit_code == 130)) && return
    # Check if command matches any blacklist pattern
    for pattern in "${SOUND_BLACKLIST[@]}"; do
        [[ "$cmd" =~ $pattern ]] && return
    done
    # Panes started by primary-apps-dev/dev-tmux.sh are tagged @dev_name; their watchers
    # exiting or crashing shouldn't ring
    if [[ -n $TMUX_PANE && -n $(tmux show-options -pqv -t "$TMUX_PANE" @dev_name 2>/dev/null) ]]; then
        return
    fi
    if ((exit_code == 0)); then
        _bells_play ok      # Frog
    else
        _bells_play fail    # Sosumi
    fi
}
