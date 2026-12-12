# Security

ollama-sidecar writes a service definition into your home folder, can run Ollama's official installer (only with `--install-ollama`),
and downloads a model (only when you name one or answer yes). It handles no secrets: Ollama needs no key, and the kernel record
it prints holds none.

`--install-ollama` pipes the official installer (`https://ollama.com/install.sh`) into `sh`. That script is not pinned or verified
by this tool; it is shown before it runs and runs only on request. Arguments that reach a service file (`--context`, model names, paths)
are checked for newlines and delimiters first.

Report a problem privately through GitHub's "Report a vulnerability" on this repository, not in a public issue. Useful reports:
a way to make it download or run something you did not ask for, a service that listens beyond `127.0.0.1`, or a path it writes outside
your home folder.
