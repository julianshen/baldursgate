# Devcontainers

This repository includes two Go-focused devcontainer definitions with Codex support:

- `go1.25/devcontainer.json` for Go 1.25 toolchains.
- `go1.26/devcontainer.json` for Go 1.26 toolchains.

Both definitions:

- build from `mcr.microsoft.com/devcontainers/go` images,
- install Node.js 22 via Dev Container Features,
- install the Codex CLI (`@openai/codex`) during `postCreateCommand`.

## Usage

In VS Code:

1. Open the Command Palette.
2. Choose **Dev Containers: Open Folder in Container...**.
3. Select either `go1.25` or `go1.26`.

After container creation, verify tools:

```bash
go version
codex --version
```
