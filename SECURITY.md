# Security

ollama-sidecar writes a service definition into your home folder, can run Ollama's official installer (only with `--install-ollama`),
and downloads a model (only when you name one or answer yes). It handles no secrets: Ollama needs no key, and the kernel record
it prints holds none.

Report a problem privately through GitHub's "Report a vulnerability" on this repository, not in a public issue. Useful reports:
a way to make it download or run something you did not ask for, a service that listens beyond `127.0.0.1`, or a path it writes outside
your home folder.
