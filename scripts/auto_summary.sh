#!/usr/bin/env bash
# Shared auto-summary state and scheduler helpers (Bash 3.2).
# SUMMARY_* variables are read by the scripts that source this file.
# shellcheck disable=SC2034

summary_safe_file() {
  [ ! -L "$1" ] && { [ ! -e "$1" ] || [ -f "$1" ]; }
}

summary_safe_directory() {
  [ ! -L "$1" ] && { [ ! -e "$1" ] || [ -d "$1" ]; }
}

summary_read_config() {
  local line key value
  SUMMARY_ENABLED=0 SUMMARY_RUNNER=none SUMMARY_CLI='' SUMMARY_SCHEDULER=none SUMMARY_PATH=''
  summary_safe_directory "$STATE_DIR" && summary_safe_file "$STATE_DIR/auto-summary.conf" || return 1
  [ -f "$STATE_DIR/auto-summary.conf" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in *=*) key="${line%%=*}"; value="${line#*=}" ;; *) continue ;; esac
    case "$key" in
      enabled) SUMMARY_ENABLED="$value" ;;
      runner) SUMMARY_RUNNER="$value" ;;
      cli) SUMMARY_CLI="$value" ;;
      scheduler) SUMMARY_SCHEDULER="$value" ;;
      path) SUMMARY_PATH="$value" ;;
    esac
  done < "$STATE_DIR/auto-summary.conf"
}

summary_write_file() {
  local target="$1" value="$2" temporary
  summary_safe_file "$target" || return 1
  temporary="$(mktemp "${target%/*}/.auto-summary.XXXXXX")" || return 1
  if chmod 600 "$temporary" && printf '%s\n' "$value" > "$temporary" && mv -f -- "$temporary" "$target"; then
    return 0
  fi
  rm -f -- "$temporary"
  return 1
}

summary_write_config() {
  summary_safe_directory "$STATE_DIR" || return 1
  summary_write_file "$STATE_DIR/auto-summary.conf" "enabled=$SUMMARY_ENABLED
runner=$SUMMARY_RUNNER
cli=$SUMMARY_CLI
scheduler=$SUMMARY_SCHEDULER
path=$SUMMARY_PATH"
}

summary_prepare_work() {
  summary_safe_directory "$STATE_DIR" && [ -d "$STATE_DIR" ] || return 1
  SUMMARY_WORK="$STATE_DIR/auto-summary"
  summary_safe_directory "$SUMMARY_WORK" || return 1
  mkdir -p "$SUMMARY_WORK" && chmod 700 "$SUMMARY_WORK"
}

summary_periods() {
  local today="${AI_SESSION_KIT_TODAY:-$(date +%Y-%m-%d)}" normalized first
  case "$today" in
    [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;;
    *) return 1 ;;
  esac
  first="${today%-*}-01"
  if normalized="$(date -j -f '%Y-%m-%d' "$today" '+%Y-%m-%d' 2>/dev/null)"; then
    [ "$normalized" = "$today" ] || return 1
    SUMMARY_WEEK="$(date -j -v-7d -f '%Y-%m-%d' "$today" '+%G-W%V' 2>/dev/null)" || return 1
    SUMMARY_MONTH="$(date -j -v-1m -f '%Y-%m-%d' "$first" '+%Y-%m' 2>/dev/null)" || return 1
  else
    normalized="$(date -d "$today" '+%Y-%m-%d' 2>/dev/null)" || return 1
    [ "$normalized" = "$today" ] || return 1
    SUMMARY_WEEK="$(date -d "$today -7 days" '+%G-W%V' 2>/dev/null)" || return 1
    SUMMARY_MONTH="$(date -d "$first -1 month" '+%Y-%m' 2>/dev/null)" || return 1
  fi
}

summary_shell_quote() {
  local escaped
  escaped="$(printf '%s' "$1" | sed "s/'/'\\\\''/g")" || return 1
  printf "'%s'" "$escaped"
}

summary_scheduler_paths() {
  local directory
  SUMMARY_PLIST="$USER_HOME/Library/LaunchAgents/com.ai-session-kit.auto-summary.plist"
  SUMMARY_UNITS="$USER_HOME/.config/systemd/user"
  SUMMARY_SERVICE="$SUMMARY_UNITS/ai-session-kit-auto-summary.service"
  SUMMARY_TIMER="$SUMMARY_UNITS/ai-session-kit-auto-summary.timer"
  case "$1" in
    launchd)
      for directory in "$USER_HOME/Library" "$USER_HOME/Library/LaunchAgents"; do
        summary_safe_directory "$directory" || return 1
      done
      ;;
    systemd)
      for directory in "$USER_HOME/.config" "$USER_HOME/.config/systemd" "$SUMMARY_UNITS"; do
        summary_safe_directory "$directory" || return 1
      done
      ;;
  esac
}

summary_owned_file() {
  summary_safe_file "$1" && [ -f "$1" ] && grep -Fq 'ai-session-kit' "$1"
}

summary_cron_contents() {
  local contents status
  SUMMARY_CRON_EXISTS=1 SUMMARY_CRON_CONTENTS='' SUMMARY_CRON_RAW=''
  contents="$(
    {
      errors="$("${AI_SESSION_KIT_CRONTAB:-crontab}" -l 2>&1 >&3)" && exit 0
      if [[ "$errors" == *'no crontab for'* ]]; then
        exit 2
      fi
      exit 1
    } 3>&1
  )" && status=0 || status=$?
  case "$status" in
    0) ;;
    2) SUMMARY_CRON_EXISTS=0; contents='' ;;
    *) return 1 ;;
  esac
  SUMMARY_CRON_RAW="$contents"
  SUMMARY_CRON_CONTENTS="$(printf '%s\n' "$contents" | sed '/# ai-session-kit-auto-summary[[:space:]]*$/d')"
}

summary_remove_scheduler() {
  local scheduler="$1" file failed=0 has_units=0
  summary_scheduler_paths "$scheduler" || return 1
  case "$scheduler" in
    launchd)
      if [ -e "$SUMMARY_PLIST" ] || [ -L "$SUMMARY_PLIST" ]; then
        summary_owned_file "$SUMMARY_PLIST" || return 1
        "${AI_SESSION_KIT_LAUNCHCTL:-launchctl}" bootout "gui/$(id -u)" "$SUMMARY_PLIST" >/dev/null 2>&1 || true
        rm -f -- "$SUMMARY_PLIST" || failed=1
      fi
      ;;
    systemd)
      for file in "$SUMMARY_SERVICE" "$SUMMARY_TIMER"; do
        if [ -e "$file" ] || [ -L "$file" ]; then
          summary_owned_file "$file" || return 1
          has_units=1
        fi
      done
      if [ "$has_units" -eq 1 ]; then
        "${AI_SESSION_KIT_SYSTEMCTL:-systemctl}" --user disable --now ai-session-kit-auto-summary.timer >/dev/null 2>&1 || failed=1
        for file in "$SUMMARY_SERVICE" "$SUMMARY_TIMER"; do
          [ ! -f "$file" ] || rm -f -- "$file" || failed=1
        done
        "${AI_SESSION_KIT_SYSTEMCTL:-systemctl}" --user daemon-reload >/dev/null 2>&1 || failed=1
      fi
      ;;
    cron)
      summary_cron_contents || return 1
      if [ "$SUMMARY_CRON_RAW" != "$SUMMARY_CRON_CONTENTS" ]; then
        printf '%s\n' "$SUMMARY_CRON_CONTENTS" | "${AI_SESSION_KIT_CRONTAB:-crontab}" - || failed=1
      fi
      ;;
    none|'') ;;
    *) return 1 ;;
  esac
  return "$failed"
}

summary_remove_all_schedulers() {
  local scheduler tool failed=0
  for scheduler in launchd systemd cron; do
    case "$scheduler" in
      launchd) tool="${AI_SESSION_KIT_LAUNCHCTL:-launchctl}" ;;
      systemd) tool="${AI_SESSION_KIT_SYSTEMCTL:-systemctl}" ;;
      cron) tool="${AI_SESSION_KIT_CRONTAB:-crontab}" ;;
    esac
    command -v "$tool" >/dev/null 2>&1 || continue
    summary_remove_scheduler "$scheduler" || failed=1
  done
  return "$failed"
}

summary_xml_escape() {
  printf '%s' "$1" | sed 's/\&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g; s/"/\&quot;/g'
}

summary_unit_quote() {
  local escaped="$1"
  escaped="${escaped//\\/\\\\}"
  escaped="${escaped//\"/\\\"}"
  escaped="${escaped//%/%%}"
  printf '"%s"' "$escaped"
}

summary_install_scheduler() {
  local scheduler="$1" runner="$RUNTIME_DIR/hooks/auto-summary.sh" file content remaining command
  summary_scheduler_paths "$scheduler" || return 1
  case "$scheduler" in
    launchd)
      if [ -e "$SUMMARY_PLIST" ] || [ -L "$SUMMARY_PLIST" ]; then
        summary_owned_file "$SUMMARY_PLIST" || return 1
        "${AI_SESSION_KIT_LAUNCHCTL:-launchctl}" bootout "gui/$(id -u)" "$SUMMARY_PLIST" >/dev/null 2>&1 || true
      fi
      mkdir -p "${SUMMARY_PLIST%/*}" || return 1
      content="<?xml version=\"1.0\" encoding=\"UTF-8\"?>
<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">
<!-- ai-session-kit -->
<plist version=\"1.0\"><dict>
<key>Label</key><string>com.ai-session-kit.auto-summary</string>
<key>ProgramArguments</key><array><string>/bin/bash</string><string>$(summary_xml_escape "$runner")</string></array>
<key>EnvironmentVariables</key><dict>
<key>KB_VAULT</key><string>$(summary_xml_escape "$VAULT")</string>
<key>AI_SESSION_KIT_STATE_DIR</key><string>$(summary_xml_escape "$STATE_DIR")</string>
</dict>
<key>StartInterval</key><integer>3600</integer>
<key>RunAtLoad</key><true/>
<key>StandardOutPath</key><string>/dev/null</string>
<key>StandardErrorPath</key><string>/dev/null</string>
</dict></plist>"
      summary_write_file "$SUMMARY_PLIST" "$content" || return 1
      "${AI_SESSION_KIT_LAUNCHCTL:-launchctl}" bootstrap "gui/$(id -u)" "$SUMMARY_PLIST" >/dev/null 2>&1
      ;;
    systemd)
      for file in "$SUMMARY_SERVICE" "$SUMMARY_TIMER"; do
        if [ -e "$file" ] || [ -L "$file" ]; then
          summary_owned_file "$file" || return 1
        fi
      done
      mkdir -p "$SUMMARY_UNITS" || return 1
      content="# ai-session-kit
[Unit]
Description=AI session kit auto-summary
[Service]
Type=oneshot
Environment=$(summary_unit_quote "KB_VAULT=$VAULT")
Environment=$(summary_unit_quote "AI_SESSION_KIT_STATE_DIR=$STATE_DIR")
ExecStart=/bin/bash $(summary_unit_quote "${runner//\$/\$\$}")"
      summary_write_file "$SUMMARY_SERVICE" "$content" || return 1
      content="# ai-session-kit
[Unit]
Description=AI session kit auto-summary timer
[Timer]
OnBootSec=5min
OnCalendar=hourly
Persistent=true
[Install]
WantedBy=timers.target"
      summary_write_file "$SUMMARY_TIMER" "$content" || return 1
      "${AI_SESSION_KIT_SYSTEMCTL:-systemctl}" --user daemon-reload >/dev/null 2>&1 &&
        "${AI_SESSION_KIT_SYSTEMCTL:-systemctl}" --user enable --now ai-session-kit-auto-summary.timer >/dev/null 2>&1
      ;;
    cron)
      summary_cron_contents || return 1
      remaining="$SUMMARY_CRON_CONTENTS"
      command="KB_VAULT=$(summary_shell_quote "$VAULT") AI_SESSION_KIT_STATE_DIR=$(summary_shell_quote "$STATE_DIR") /bin/bash $(summary_shell_quote "$runner") >/dev/null 2>&1"
      command="${command//%/\\%}"
      {
        [ -z "$remaining" ] || printf '%s\n' "$remaining"
        printf '@hourly %s # ai-session-kit-auto-summary\n@reboot %s # ai-session-kit-auto-summary\n' "$command" "$command"
      } | "${AI_SESSION_KIT_CRONTAB:-crontab}" -
      ;;
    none) return 0 ;;
    *) return 1 ;;
  esac
}
