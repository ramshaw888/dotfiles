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
    # Ring the terminal bell rather than spawning afplay: macOS 15's coreaudiod leaks ~2 MB and
    # ~27 Mach ports per short-lived audio client and never frees them, so an afplay per
    # command grows it to GBs. iTerm plays the bell from its one long-lived audio client.
    printf '\a'
}
