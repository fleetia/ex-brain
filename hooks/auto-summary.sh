#!/usr/bin/env bash

set -u
umask 077

STATE_DIR="${AI_SESSION_KIT_STATE_DIR:-}"
case "$STATE_DIR" in /*) ;; *) exit 0 ;; esac
case "${KB_VAULT:-}" in /*) ;; *) exit 0 ;; esac
[ -d "$KB_VAULT" ] || exit 0
. "${BASH_SOURCE[0]%/*}/../scripts/auto_summary.sh"

summary_read_config || exit 0
[ "$SUMMARY_ENABLED" = 1 ] || exit 0
case "$SUMMARY_RUNNER" in claude|codex) ;; *) exit 0 ;; esac
summary_prepare_work || exit 0
summary_periods || exit 0
now="${AI_SESSION_KIT_NOW_EPOCH:-$(date +%s)}"
case "$now" in ''|*[!0-9]*) exit 0 ;; esac
[ "${#now}" -le 12 ] || exit 0
now=$((10#$now))

lock="$SUMMARY_WORK/lock"
summary_safe_directory "$lock" || exit 0
if ! mkdir "$lock" 2>/dev/null; then
  modified="$(stat -f '%m' "$lock" 2>/dev/null)" || modified="$(stat -c '%Y' "$lock" 2>/dev/null)" || exit 0
  case "$modified" in ''|*[!0-9]*) exit 0 ;; esac
  [ $((now - modified)) -gt 10800 ] || exit 0
  rmdir "$lock" 2>/dev/null && mkdir "$lock" 2>/dev/null || exit 0
fi
trap 'rmdir "$lock" 2>/dev/null || true' EXIT
trap 'exit 0' HUP INT TERM

run_summary() {
  local kind="$1" period="$2" done_file attempts log prior='' count=0 last=0 extra='' prompt status=1
  done_file="$SUMMARY_WORK/$kind-done"
  attempts="$SUMMARY_WORK/$kind-attempts"
  log="$SUMMARY_WORK/last-$kind.log"
  summary_safe_file "$done_file" && summary_safe_file "$attempts" && summary_safe_file "$log" || return 0
  if [ -f "$done_file" ] && [ "$(cat "$done_file")" = "$period" ]; then
    return 0
  fi
  if [ -f "$KB_VAULT/00.memory/$kind/$period.md" ]; then
    summary_write_file "$done_file" "$period"
    return 0
  fi
  if [ -f "$attempts" ]; then
    read -r prior count last extra < "$attempts" || true
    if [ "$prior" = "$period" ]; then
      case "$count:$last:$extra" in *[!0-9:]*|::*|*::*) return 0 ;; esac
      [ -n "$count" ] && [ -n "$last" ] && [ -z "$extra" ] || return 0
      [ "${#count}" -le 3 ] && [ "${#last}" -le 12 ] || return 0
      count=$((10#$count)) last=$((10#$last))
      [ "$count" -lt 3 ] && [ $((now - last)) -ge 21600 ] || return 0
    else
      count=0
    fi
  fi
  prompt="AI_SESSION_KIT_UNATTENDED $kind-summary skill을 무인 실행 규칙대로 실행해. 대상 기간: $period."
  : > "$log" && chmod 600 "$log" || return 0
  case "$SUMMARY_CLI" in
    /*)
      if [ -f "$SUMMARY_CLI" ] && [ -x "$SUMMARY_CLI" ]; then
        (
          cd "$KB_VAULT" || exit 1
          if [ -n "$SUMMARY_PATH" ]; then
            export PATH="$SUMMARY_PATH"
          fi
          if [ "$SUMMARY_RUNNER" = claude ]; then
            "$SUMMARY_CLI" -p "$prompt" --permission-mode acceptEdits --allowedTools 'Read,Glob,Grep,Skill' --disallowedTools 'Bash,WebFetch,WebSearch,Agent'
          else
            "$SUMMARY_CLI" exec --skip-git-repo-check -s workspace-write -C "$KB_VAULT" "$prompt"
          fi
        ) > "$log" 2>&1
        status=$?
      fi
      ;;
  esac
  if [ "$status" -eq 0 ] &&
    { [ -f "$KB_VAULT/00.memory/$kind/$period.md" ] ||
      [ "$(awk 'NF {line=$0} END {print line}' "$log")" = AI_SESSION_KIT_NO_RECORDS ]; }; then
    if summary_write_file "$done_file" "$period"; then
      rm -f -- "$attempts"
    fi
  else
    summary_write_file "$attempts" "$period $((count + 1)) $now"
  fi
  return 0
}

run_summary weekly "$SUMMARY_WEEK"
run_summary monthly "$SUMMARY_MONTH"
exit 0
