#!/usr/bin/env bash
# Import only BlueOnyx settings passed to the container's PID 1.
__blueonyx_import_container_environment() {
  local entry env_name
  [ -r /proc/1/environ ] || return 0
  while IFS= read -r -d '' entry; do
    env_name="${entry%%=*}"
    if [[ "$env_name" =~ ^BLUEONYX_[A-Z0-9_]+$ || "$env_name" =~ ^(TZ|DEBUGGER|DEBUGGER_OPTIONS)$ ]] && [[ ! -v "$env_name" ]]; then
      export "${env_name}=${entry#*=}"
    fi
  done < /proc/1/environ
}
__blueonyx_import_container_environment
