#!/usr/bin/env bash
set -euo pipefail

. "${BASH_SOURCE[0]%/*}/update_common.sh"
STATE_DIR="${AI_SESSION_KIT_STATE_DIR:-${AI_SESSION_KIT_USER_HOME:-$HOME}/.ai-session-kit}"
UPDATE_WORK=''

update_fail() {
  printf '✗ 업데이트 실패: %s\n' "$*" >&2
  exit 1
}

update_cleanup() {
  if [ -n "$UPDATE_WORK" ] && update_safe_directory "$STATE_DIR" &&
    update_safe_directory "$STATE_DIR/updates" && update_safe_directory "$UPDATE_WORK"; then
    rm -rf -- "$UPDATE_WORK"
  fi
}

update_extract() {
  local archive="$1" destination="$2" entries entry modes
  if command -v unzip >/dev/null 2>&1; then
    entries="$(unzip -Z -1 "$archive")" || return 1
    modes="$(unzip -Z -l "$archive")" || return 1
    if LC_ALL=C grep -Eq '^[lbcpst][rwxstST?-]' <<< "$modes"; then return 1; fi
    while IFS= read -r entry; do
      case "$entry" in cli/*) ;; *) return 1 ;; esac
      case "/${entry%/}/" in *'/../'*|*'/./'*|*'//'*) return 1 ;; esac
      case "$entry" in *'\'*|*:*|*$'\r'*|*$'\t'*) return 1 ;; esac
    done <<< "$entries"
    unzip -q "$archive" -d "$destination" || return 1
  elif command -v python3 >/dev/null 2>&1; then
    python3 -I - "$archive" <<'PY'
import stat, sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as archive:
    for entry in archive.infolist():
        path = entry.filename
        parts = path.rstrip('/').split('/')
        mode = entry.external_attr >> 16
        if (not path.startswith('cli/') or any(p in ('', '.', '..') for p in parts)
                or '\\' in path or ':' in path or any(ord(c) < 32 for c in path)
                or stat.S_IFMT(mode) not in (0, stat.S_IFREG, stat.S_IFDIR)):
            sys.exit('안전하지 않은 zip 경로 또는 파일 종류')
PY
    [ "$?" -eq 0 ] || return 1
    python3 -I -m zipfile -e "$archive" "$destination" || return 1
  else
    update_fail 'unzip 또는 python3를 설치하세요.'
  fi
  [ -z "$(find "$destination" ! -type f ! -type d -print -quit)" ]
}

update_main() {
  if [ "${1:-}" = --check ]; then
    update_refresh_cache >/dev/null 2>&1
    return 0
  fi
  update_safe_directory "$STATE_DIR" && [ -d "$STATE_DIR" ] || update_fail '설치 상태 폴더가 안전하지 않습니다.'
  local installed vault release tag asset zip_url sums_url expected actual archive version candidate
  installed="$(update_installed_version)" || update_fail '설치된 VERSION을 읽을 수 없습니다.'
  update_valid_version "$installed" || update_fail 'dev 또는 유효하지 않은 설치 버전은 자동 업데이트할 수 없습니다.'
  vault="$(update_read_vault)" || update_fail 'install-state에서 vault를 확인할 수 없습니다.'
  command -v jq >/dev/null 2>&1 || update_fail 'jq를 설치하세요.'
  release="$(update_fetch "${AI_SESSION_KIT_UPDATE_API:-https://api.github.com/repos/fleetia/ex-brain/releases/latest}")" || update_fail '최신 릴리스를 조회하지 못했습니다.'
  tag="$(printf '%s' "$release" | jq -er '.tag_name | select(type == "string")')" || update_fail '릴리스 tag가 없습니다.'
  [[ "$tag" == v* ]] && update_valid_version "${tag#v}" || update_fail '릴리스 tag 형식이 올바르지 않습니다.'
  if ! update_is_newer "$tag" "$installed"; then
    printf '이미 최신 버전입니다 (v%s).\n' "$installed"
    return 0
  fi
  asset="ai-session-kit-cli-$tag.zip"
  zip_url="$(printf '%s' "$release" | jq -er --arg name "$asset" '[.assets[] | select(.name == $name)] | select(length == 1) | .[0].browser_download_url | select(type == "string" and startswith("https://"))')" || update_fail 'CLI zip asset이 없습니다.'
  sums_url="$(printf '%s' "$release" | jq -er '[.assets[] | select(.name == "SHA256SUMS")] | select(length == 1) | .[0].browser_download_url | select(type == "string" and startswith("https://"))')" || update_fail 'SHA256SUMS asset이 없습니다.'
  update_safe_directory "$STATE_DIR/updates" || update_fail '다운로드 폴더가 안전하지 않습니다.'
  mkdir -p "$STATE_DIR/updates"
  chmod 700 "$STATE_DIR/updates"
  candidate="$STATE_DIR/updates/$tag"
  if ! mkdir "$candidate" 2>/dev/null; then
    if [ -e "$candidate" ] || [ -L "$candidate" ]; then
      update_fail "같은 버전의 다운로드 폴더가 이미 있습니다: $candidate. 진행 중인 업데이트가 없다면 이 폴더를 지운 뒤 다시 실행하세요."
    fi
    update_fail "다운로드 폴더를 만들지 못했습니다: $candidate"
  fi
  UPDATE_WORK="$candidate"
  chmod 700 "$UPDATE_WORK"
  trap update_cleanup EXIT
  archive="$UPDATE_WORK/$asset"
  update_fetch --download --output "$archive" "$zip_url" || update_fail 'CLI zip 다운로드에 실패했습니다.'
  update_fetch --download --output "$UPDATE_WORK/SHA256SUMS" "$sums_url" || update_fail 'SHA256SUMS 다운로드에 실패했습니다.'
  expected="$(awk -v name="$asset" 'length($1) == 64 && $1 !~ /[^a-fA-F0-9]/ && substr($0,65) == "  " name {print tolower($1)}' "$UPDATE_WORK/SHA256SUMS")"
  [[ "$expected" =~ ^[a-f0-9]{64}$ ]] || update_fail 'SHA256SUMS에 유일한 CLI 체크섬이 없습니다.'
  if command -v shasum >/dev/null 2>&1; then
    actual="$(shasum -a 256 "$archive")"
  elif command -v sha256sum >/dev/null 2>&1; then
    actual="$(sha256sum "$archive")"
  else
    update_fail 'shasum 또는 sha256sum을 설치하세요.'
  fi
  [ "${actual%% *}" = "$expected" ] || update_fail '체크섬이 일치하지 않습니다. 설치하지 않았습니다.'
  mkdir "$UPDATE_WORK/extracted"
  update_extract "$archive" "$UPDATE_WORK/extracted" || update_fail '안전하지 않거나 손상된 zip입니다. 설치하지 않았습니다.'
  version="$(cat "$UPDATE_WORK/extracted/cli/VERSION" 2>/dev/null)" || update_fail 'zip에 VERSION이 없습니다.'
  [ "$version" = "${tag#v}" ] || update_fail 'zip의 VERSION과 릴리스 tag가 다릅니다.'
  AI_SESSION_KIT_USER_HOME="${STATE_DIR%/*}" bash "$UPDATE_WORK/extracted/cli/setup.sh" "$vault" || update_fail 'setup 실행에 실패했습니다. 위 복원 결과를 확인하세요.'
  printf '✓ %s 업데이트 완료. 새 세션부터 적용됩니다.\n' "$tag"
}

update_main "$@"
