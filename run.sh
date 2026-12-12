#!/bin/bash
set -e

CONTAINER_RUNTIME=
CONTAINER_NAME=
WORKSPACE_DIR=
RUN_OPTIONS=()
EXTRA_RUNTIME_OPTIONS=()
PERSISTENCE_MODE=temporary
PERSISTENCE_STATUS="🗑️ temporary"
INSECURE_MODE=0
COMMAND=()

usage() {
  cat <<'EOF'
Usage: run.sh [--persistent|-p] [--insecure] [--runtime-option ARG]... [--] [command [args...]]
       run.sh ps
       run.sh rm [name]

Launch the development container for the current directory.

Commands:
  ps                List all devpod containers
  rm [name]         Remove a devpod by workspace/container name, or the current
                    directory's devpod when name is omitted

Options:
  -p, --persistent  Keep the container after it exits
  --insecure        Enable privileged container options
  --wayland         Enable Wayland support
  --runtime-option ARG
                    Pass one argument to podman/docker run (repeatable)
  -h, --help        Show this help message
  --                Stop processing launcher options

With no command a shell is started. Commands and arguments are passed to the
container.
EOF
}

parse_options() {
  RUN_OPTIONS=(--rm)
  EXTRA_RUNTIME_OPTIONS=()
  PERSISTENCE_MODE=temporary
  PERSISTENCE_STATUS="🗑️ temporary"
  INSECURE_MODE=0

  while (($# > 0)); do
    case "$1" in
      --help|-h)
        usage
        exit 0
        ;;
      --persistent|-p)
        RUN_OPTIONS=()
        PERSISTENCE_MODE=persistent
        PERSISTENCE_STATUS="💾 persistent"
        shift
        ;;
      --insecure)
        INSECURE_MODE=1
        shift
        ;;
      --wayland)
        WAYLAND=1
        shift
        ;;
      --runtime-option)
        if (($# < 2)) || [[ -z "$2" ]]; then
          printf 'Error: --runtime-option requires a non-empty argument.\n' >&2
          return 2
        fi
        EXTRA_RUNTIME_OPTIONS+=("$2")
        shift 2
        ;;
      --runtime-option=*)
        if [[ -z "${1#*=}" ]]; then
          printf 'Error: --runtime-option requires a non-empty argument.\n' >&2
          return 2
        fi
        EXTRA_RUNTIME_OPTIONS+=("${1#*=}")
        shift
        ;;
      --)
        shift
        break
        ;;
      -*)
        printf 'Error: unknown option: %s\n' "$1" >&2
        usage
        return 2
        ;;
      *)
        break
        ;;
    esac
  done

  if (($# == 0)); then
    set -- /bin/bash
  fi
  COMMAND=("$@")
}

select_container_runtime() {
  if command -v podman >/dev/null 2>&1; then
    CONTAINER_RUNTIME=podman
  elif command -v docker >/dev/null 2>&1; then
    CONTAINER_RUNTIME=docker
  else
    printf 'Error: neither Podman nor Docker is installed.\n' >&2
    return 1
  fi
}

set_container_name() {
  local directory_name

  if (($# > 0)); then
    directory_name=${1#devpod-}
  else
    WORKSPACE_DIR=$(basename -- "$PWD")
    if [[ -z "$WORKSPACE_DIR" || "$WORKSPACE_DIR" == / ]]; then
      WORKSPACE_DIR=workspace
    fi
    directory_name=$WORKSPACE_DIR
  fi

  directory_name=$(printf '%s' "$directory_name" | LC_ALL=C sed 's/[^a-zA-Z0-9_.-]/-/g; s/^[^a-zA-Z0-9]*//')
  if [[ -z "$directory_name" ]]; then
    if (($# > 0)); then
      printf 'Error: invalid devpod name.\n' >&2
      return 2
    fi
    directory_name=agent
  fi
  CONTAINER_NAME="devpod-$directory_name"
}

container_exists() {
  "$CONTAINER_RUNTIME" inspect "$CONTAINER_NAME" >/dev/null 2>&1
}

list_devpods() {
  local containers
  containers=$("$CONTAINER_RUNTIME" ps -a --format '{{.Names}}\t{{.Status}}\t{{.Image}}')
  printf 'NAME\tSTATUS\tIMAGE\n'
  awk -F '\t' '$1 ~ /^devpod-/ { print }' <<<"$containers"
}

remove_devpod() {
  if (($# > 1)); then
    printf 'Error: rm accepts at most one devpod name.\n' >&2
    return 2
  fi

  set_container_name "$@"
  if ! container_exists; then
    printf 'Error: devpod container %s does not exist.\n' "$CONTAINER_NAME" >&2
    return 1
  fi

  "$CONTAINER_RUNTIME" rm -f "$CONTAINER_NAME"
}

enter_existing_container() {
  local is_running auto_remove

  is_running=$("$CONTAINER_RUNTIME" inspect --format '{{.State.Running}}' "$CONTAINER_NAME")
  auto_remove=$("$CONTAINER_RUNTIME" inspect --format '{{.HostConfig.AutoRemove}}' "$CONTAINER_NAME")
  if [[ "$auto_remove" == true ]]; then
    PERSISTENCE_MODE=temporary
    PERSISTENCE_STATUS="temporary 🗑️"
  else
    PERSISTENCE_MODE=persistent
    PERSISTENCE_STATUS="persistent 💾"
  fi

  if [[ "$is_running" == true ]]; then
    printf 'Entering running 🟢 %s container %s...\n' "$PERSISTENCE_STATUS" "$CONTAINER_NAME"
    exec "$CONTAINER_RUNTIME" exec -it "$CONTAINER_NAME" "${COMMAND[@]}"
  fi

  printf 'Re-Starting %s container %s...\n' "$PERSISTENCE_STATUS" "$CONTAINER_NAME"
  exec "$CONTAINER_RUNTIME" start -ai "$CONTAINER_NAME"
}

prepare_host_directories() {
  mkdir -p \
    "$HOME/.local/share/opencode" \
    "$HOME/.cache/opencode" \
    "$HOME/.config/opencode"
}

create_container() {
  printf 'Creating new %s container %s...\n' "$PERSISTENCE_STATUS" "$CONTAINER_NAME"

  local container_options=(
    --name "$CONTAINER_NAME"
    --hostname "$CONTAINER_NAME"
    --network=host
    -v /etc/localtime:/etc/localtime:ro
    --env "DISPLAY=${DISPLAY:-}"
    --env "DEVPOD_PERSISTENCE=$PERSISTENCE_MODE"
    --env "INSECURE=$INSECURE_MODE"
    --env QT_X11_NO_MITSHM=1
    -v "$HOME/.local/share/opencode:/root/.local/share/opencode"
    -v "$HOME/.cache/opencode:/root/.cache/opencode"
    -v "$HOME/.config/opencode:/root/.config/opencode"
    -v "$PWD:/$WORKSPACE_DIR"
    -w "/$WORKSPACE_DIR"
  )

  if [[ -f "$HOME/.gitconfig" ]]; then
    container_options+=(-v "$HOME/.gitconfig:/root/.gitconfig:ro")
  fi

  if ((WAYLAND)); then
    container_options+=(
      -v /dev/shm:/dev/shm
      --env WAYLAND_DISPLAY=$WAYLAND_DISPLAY
      --env XDG_RUNTIME_DIR=/tmp 
      -v $XDG_RUNTIME_DIR/$WAYLAND_DISPLAY:/tmp/$WAYLAND_DISPLAY:ro
      -v /run/dbus/system_bus_socket:/run/dbus/system_bus_socket:ro
      --security-opt label=disable
    )
    echo "⚠️ You selected Wayland support, in order for the display to work you must MANUALLY allow container access to the Wayland socket, run:"
    echo "chmod 666 $XDG_RUNTIME_DIR/$WAYLAND_DISPLAY"
    echo "on the host machine."
  fi

  if ((INSECURE_MODE)); then
    container_options+=(
      --privileged
      --device /dev/fuse:rw
      --security-opt unmask=ALL
      --security-opt seccomp=unconfined
      --security-opt label=disable
    )
  fi

  "$CONTAINER_RUNTIME" run -it "${RUN_OPTIONS[@]}" "${container_options[@]}" \
    "${EXTRA_RUNTIME_OPTIONS[@]}" devpod "${COMMAND[@]}"
}

main() {
  case "${1:-}" in
    ps)
      if (($# != 1)); then
        printf 'Error: ps does not accept arguments.\n' >&2
        return 2
      fi
      select_container_runtime
      list_devpods
      return
      ;;
    rm)
      shift
      select_container_runtime
      remove_devpod "$@"
      return
      ;;
    --help|-h)
      usage
      return
      ;;
  esac

  parse_options "$@"
  select_container_runtime
  set_container_name

  if container_exists; then
    enter_existing_container
  fi

  prepare_host_directories
  create_container
}

main "$@"
