# Shared by the scripts in this folder.

# render_template FILE NAME...: print FILE with every ${NAME} replaced by that variable's value.
# Everything else stays as it is; an "eval echo" would eat the quotes, and Docker Compose
# refuses restart: no without them.
render_template() {
  local text name
  text=$(cat "$1") || return 1
  shift
  for name in "$@"; do
    text=${text//"\${$name}"/"${!name}"}
  done
  printf '%s\n' "$text"
}

# set_config FILE NAME VALUE: set NAME=VALUE in an env file, whatever characters VALUE contains.
set_config() {
  local tmp="$1.tmp"
  { grep -v "^$2=" "$1"; printf '%s=%s\n' "$2" "$3"; } > "$tmp" && mv "$tmp" "$1"
}

get_config() {
  sed -n "s/^$2=//p" "$1" 2>/dev/null | tail -n 1
}

# The Compose command with its full path (systemd wants that): v1 on HiFiBerryOS, the plugin elsewhere.
find_compose() {
  if command -v docker-compose >/dev/null 2>&1; then
    command -v docker-compose
  elif docker compose version >/dev/null 2>&1; then
    echo "$(command -v docker) compose"
  else
    return 1
  fi
}
