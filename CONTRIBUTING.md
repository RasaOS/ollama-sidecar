# Contributing

- Bash, no dependencies, no `npm`. Keep it readable with `set -euo pipefail`.
- Nothing is downloaded or installed without the user naming it (`--pull`, `--install-ollama`) or answering yes. `--yes` alone never downloads.
- Every row in `models-by-ram.json` carries its evidence. Mark a row `measured` only when that model was scored on that class of machine; otherwise `estimate`, with the source.
- A change comes with a test in `tests/run.sh` that fails without it. Run `bash tests/run.sh` (no network, no Ollama needed).
- One idea per pull request. By contributing you agree your work is licensed under Apache-2.0.
