# DevPod

DevPod builds and launches a Linux development container with OpenCode, Node.js, Go, Rust, Python `uv`, and common command-line tools. The launcher mounts your current directory at `/<folder-name>` and, if `--persistent` is used, reuses a container for that directory.

## Requirements

- Linux with Bash
- Podman or Docker

The scripts prefer Podman when it is installed; otherwise they use Docker.

## Install

Install DevPod, build the container image, and add the `devpod` alias to `~/.bashrc`:

```bash
curl -fsSL https://raw.githubusercontent.com/diegocortassa/devpod/main/install.sh | bash
```

The installer stores the repository in `~/.local/share/devpod`. Reload your shell:
 
```bash
source ~/.bashrc
```

If `~/.bashrc` already defines a `devpod` alias, the installer leaves it unchanged.

You can then run `devpod` from any project directory. To rebuild the image after changing the Dockerfile, run:

```bash
cd ~/.local/share/devpod
bash build.sh
```

## Start a Workspace

Run the alias from the project directory you want to open:

```bash
cd /path/to/your/project
devpod
```

## Usage

```bash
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
```

To pass custom options to `podman run` or `docker run`, repeat `--runtime-option` for each argument:

```bash
devpod --runtime-option=--network=host --runtime-option=--cpus=4
devpod --runtime-option --env --runtime-option 'MY_VAR=hello world' -- opencode
```

Each value is passed as a single argument, without shell expansion or splitting. These arguments are appended after the launcher's built-in container options and before the image name. They also work with the Docker fallback and apply only when creating a new container, not when entering or restarting an existing one.

## Container

The container name is `devpod-<directory-name>`, derived from the current directory. If that container is already running, the launcher enters it and runs the requested command. If a persistent container exists but is stopped, the launcher starts it attached; in that case, it does not run a new command argument.

Persistence is set when the container is first created. An existing container is reused with its original mode, regardless of whether a different mode is requested on a later launch.

Existing containers keep their original mount configuration. Remove and recreate an older persistent container once to use the folder-name mount path described below.

New containers receive these environment variables:

- `DEVPOD_CONTAINER_NAME`: the container name
- `DEVPOD_PERSISTENCE`: `persistent` or `temporary`
- `INSECURE`: `1` when launched with `--insecure`, otherwise `0`

## Host Data and Devices

The launcher mounts the current directory at `/<folder-name>` and starts the command in that directory. For example, a host folder named `my-project` is available at `/my-project`. It also mounts these host directories for OpenCode data and your .gitconfig :

- `~/.local/share/opencode`
- `~/.cache/opencode`
- `~/.config/opencode`
- `~/.gitconfig`
