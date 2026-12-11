#!/usr/bin/env bash
# Shared update state helpers (Bash 3.2).

update_safe_file() {
  [ ! -L "$1" ] && { [ ! -e "$1" ] || [ -f "$1" ]; }
}

update_safe_directory() {
  [ ! -L "$1" ] && { [ ! -e "$1" ] || [ -d "$1" ]; }
}

update_write_file() {
  local target="$1" value="$2" temporary
  update_safe_directory "$STATE_DIR" && update_safe_directory "${target%/*}" &&
    update_safe_file "$target" || return 1
  temporary="$(mktemp "${target%/*}/.update.XXXXXX")" || return 1
  if chmod 600 "$temporary" && printf '%s\n' "$value" > "$temporary" && mv -f -- "$temporary" "$target"; then
    return 0
  fi
  rm -f -- "$temporary"
  return 1
}

update_read_config() {
  local line
  UPDATE_ENABLED=1
  update_safe_directory "$STATE_DIR" && update_safe_file "$STATE_DIR/update-check.conf" || return 1
  [ -f "$STATE_DIR/update-check.conf" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in enabled=0) UPDATE_ENABLED=0 ;; enabled=1) UPDATE_ENABLED=1 ;; esac
  done < "$STATE_DIR/update-check.conf"
}

update_valid_version() {
  [[ "$1" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]
}

update_is_newer() {
  local latest="${1#v}" installed="$2" index left right
  local -a latest_parts installed_parts
  [[ "$1" == v* ]] && update_valid_version "$latest" && update_valid_version "$installed" || return 1
  IFS=. read -r -a latest_parts <<< "$latest"
  IFS=. read -r -a installed_parts <<< "$installed"
  for index in 0 1 2; do
    left="${latest_parts[$index]}" right="${installed_parts[$index]}"
    [ "${#left}" -le "${#right}" ] || return 0
    [ "${#left}" -ge "${#right}" ] || return 1
    [[ "$left" > "$right" ]] && return 0
    [[ "$left" < "$right" ]] && return 1
  done
  return 1
}

update_installed_version() {
  update_safe_directory "$STATE_DIR/runtime" && update_safe_file "$STATE_DIR/runtime/VERSION" || return 1
  [ -f "$STATE_DIR/runtime/VERSION" ] || return 1
  cat "$STATE_DIR/runtime/VERSION"
}

update_fetch() {
  local max_time=10
  if [ "${1:-}" = --download ]; then max_time=300; shift; fi
  "${AI_SESSION_KIT_UPDATE_CURL:-curl}" --fail --silent --show-error --location \
    --proto '=https' --proto-redir '=https' --connect-timeout 10 --max-time "$max_time" \
    --user-agent ai-session-kit-update-check "$@"
}

update_refresh_cache() {
  local tag
  update_read_config && [ "$UPDATE_ENABLED" = 1 ] || return 0
  update_safe_directory "$STATE_DIR/update-check" && [ -d "$STATE_DIR/update-check" ] &&
    update_safe_file "$STATE_DIR/install-state" && [ -f "$STATE_DIR/install-state" ] || return 0
  tag="$(update_fetch "${AI_SESSION_KIT_UPDATE_API:-https://api.github.com/repos/fleetia/ex-brain/releases/latest}" |
    jq -er '.tag_name | select(type == "string")')" || return 0
  [[ "$tag" == v* ]] && update_valid_version "${tag#v}" || return 0
  update_read_config && [ "$UPDATE_ENABLED" = 1 ] && [ -f "$STATE_DIR/install-state" ] || return 0
  update_write_file "$STATE_DIR/update-check/latest-tag" "$tag" || return 0
}

update_context() {
  [ "${AI_SESSION_KIT_SKIP_UPDATE_CHECK:-0}" != 1 ] || return 0
  update_read_config && [ "$UPDATE_ENABLED" = 1 ] || return 0
  local work="$STATE_DIR/update-check" installed latest now last=0 command
  [ -d "$STATE_DIR" ] && update_safe_directory "$work" || return 0
  mkdir -p "$work" && chmod 700 "$work" || return 0
  update_safe_file "$work/last-check" && update_safe_file "$work/latest-tag" &&
    update_safe_file "$work/notified-tag" || return 0
  now="${AI_SESSION_KIT_NOW_EPOCH:-$(date +%s)}"
  [[ "$now" =~ ^[1-9][0-9]{0,10}$ ]] || return 0
  if [ -f "$work/last-check" ]; then last="$(cat "$work/last-check")"; fi
  [[ "$last" =~ ^(0|[1-9][0-9]{0,10})$ ]] || last=0
  if [ $((now - last)) -ge 86400 ] || [ "$last" -eq 0 ]; then
    if update_write_file "$work/last-check" "$now"; then
      if [ "${AI_SESSION_KIT_UPDATE_SYNC:-0}" = 1 ]; then
        update_refresh_cache >/dev/null 2>&1
      else
        AI_SESSION_KIT_STATE_DIR="$STATE_DIR" nohup bash "$STATE_DIR/runtime/scripts/update.sh" --check </dev/null >/dev/null 2>&1 &
      fi
    fi
  fi
  installed="$(update_installed_version)" && [ -f "$work/latest-tag" ] || return 0
  latest="$(cat "$work/latest-tag")"
  update_is_newer "$latest" "$installed" || return 0
  if [ -f "$work/notified-tag" ] && [ "$(cat "$work/notified-tag")" = "$latest" ]; then return 0; fi
  update_write_file "$work/notified-tag" "$latest" || return 0
  command="$(printf '%s' "$STATE_DIR/runtime/scripts/update.sh" | sed "s/'/'\\\\''/g")"
  printf 'ex-brain 기록 킷 새 버전 %s이 있습니다(설치된 버전 v%s). 사용자에게 한 번 알리고, 원하면 `bash '\''%s'\''`을 실행해 업데이트하세요. 실행 전에 무엇을 받는지(GitHub 릴리스 zip, 체크섬 확인 뒤 setup 재실행)를 설명하고 동의를 받으세요.\n' "$latest" "$installed" "$command"
}

update_read_vault() {
  local -a lines=()
  local line count name index
  update_safe_file "$STATE_DIR/install-state" && [ -f "$STATE_DIR/install-state" ] || return 1
  while IFS= read -r line || [ -n "$line" ]; do lines[${#lines[@]}]="$line"; done < "$STATE_DIR/install-state"
  case "${lines[0]:-}" in
    ai-session-kit-state-v1) ;;
    ai-session-kit-state-v2|ai-session-kit-state-v3)
      [ -n "${lines[2]:-}" ] && [ -n "${lines[3]:-}" ] || return 1
      if [ "${lines[0]}" = ai-session-kit-state-v3 ]; then
        count="${lines[5]:-}"
        [[ "$count" =~ ^[1-9][0-9]{0,5}$ ]] || return 1
        [ "${lines[4]:-}" = ai-session-kit-owned-skills-v1 ] && [ "${#lines[@]}" -eq $((count + 6)) ] || return 1
        for ((index=6; index<${#lines[@]}; index+=1)); do
          name="${lines[$index]}"
          [[ "$name" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ ]] || return 1
        done
      fi
      ;;
    *) return 1 ;;
  esac
  case "${lines[1]:-}" in /*) ;; *) return 1 ;; esac
  [ -d "${lines[1]}" ] || return 1
  printf '%s' "${lines[1]}"
}
