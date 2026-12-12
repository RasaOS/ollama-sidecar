# ollama-sidecar

Run a local [Ollama](https://ollama.com) model server for [galt-kernel](https://github.com/RasaOS/galt-kernel-engine) on this
machine, fetch the one model you ask for, and say whether it is healthy. Bash, no dependencies. macOS and Linux.

It never downloads anything you did not name: a model is fetched only with `--pull <model>` or when you answer **yes** at a
prompt. `--yes` alone does not download. Ollama itself is installed only with `--install-ollama` (Linux, the official script,
shown first); on macOS it tells you `brew install ollama` and stops.

## Use

```sh
./ollama-sidecar recommend                       # the model for this machine's memory, with its evidence
./ollama-sidecar install --pull gpt-oss:20b      # service up, model fetched, kernel record printed
./ollama-sidecar install --pull gpt-oss:20b --connect   # also saves the record with `galt-kernel connect`
./ollama-sidecar health --model gpt-oss:20b      # reachable? model present? context set? galt-kernel doctor
./ollama-sidecar record gpt-oss:20b              # the galt-kernel model record, as JSON
./ollama-sidecar uninstall                       # removes the service; weights stay
```

`--dry-run` prints each step and changes nothing. The service listens on `127.0.0.1:11434` only, keeps one model loaded,
unloads it after five idle minutes, and sets `OLLAMA_CONTEXT_LENGTH` (default 32768) so the kernel gets the context its
capability probe checks for.

| | macOS | Linux |
|---|---|---|
| service | launchd job `com.ai-layer.ollama` (a compatibility name: existing installs stay idempotent) | systemd **user** unit `~/.config/systemd/user/ollama.service`, no root; `loginctl enable-linger` keeps it after logout |
| Ollama | `brew install ollama` (you run it) | `--install-ollama` runs the official installer (needs sudo) |
| GPU | Metal, native (Docker has no Metal) | optional; nothing assumes NVIDIA. `contrib/docker-compose.yml` is a container alternative with the GPU block commented |
| weights | `~/ai-layer/models` | `~/ai-layer/models` |

## Which model

`models-by-ram.json` maps memory to a model, and every row says what it rests on. Only one row is **measured**:

| memory | model | context | evidence |
|---|---|---|---|
| 24 GB+ | `gpt-oss:20b` | 32768 | measured: 41/42 on the galt-kernel core suite, Mac mini M4 24 GB |
| 16 GB | `qwen3:8b` | 32768 | estimate: scored 34/42 on the 24 GB machine; not measured at 16 GB |
| 12 GB | `qwen3:4b` | 32768 | estimate: 37/42 on 24 GB; slow thinking-only turns |
| 8 GB | `llama3.2:3b` | 32768 | estimate: 25/42 on 24 GB; weak |

Models of 14B and up did not pass galt-kernel's capability probe on the 24 GB machine and are not listed. An estimate
is a guess that the model fits and holds up in less memory; `recommend` says so.

## Disk

A pull is refused unless free space stays above `AI_ROUTER_MIN_FREE_DISK_GB` (default 2) + 8 GB + the model's approximate
size (from the table; an unknown model is assumed to be 20 GB). Progress is Ollama's own output.

## Health

`health` is a report and exits 0 unless you pass `--strict`: Ollama reachable, the named model present, the context variable
set in the service file, and `galt-kernel doctor --json` when `galt-kernel` is on `PATH` (or `GALT_KERNEL_BIN`). `--json` prints one object.

## Test

`bash tests/run.sh`: stubs stand in for launchctl, systemctl, ollama, curl and galt-kernel, so nothing is installed or downloaded.

Apache-2.0. See `NOTICE`, `SECURITY.md`, `CONTRIBUTING.md`.
