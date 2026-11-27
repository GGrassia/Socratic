# Contributing

Contributions are welcome. See the Contributing section of the README for how revisions are handled.

## Licensing of contributions

This project is released under the Apache License 2.0 (see `LICENSE` and `NOTICE`). By submitting a contribution — a pull request, patch, or any change sent for inclusion — you agree that:

- you have the right to submit it, and it is your own work or you have permission to include it;
- you license it to the project under the same terms as the project, Apache 2.0;
- you are happy for it to be distributed, modified and used commercially by anyone, including in a paid product.

That last point follows from the license rather than adding to it: Apache 2.0 already permits commercial use, so there is no separate CLA to sign and no additional grant to make. If you are not comfortable with your words being resold, open an issue describing the change instead of sending a patch.

## Editing the prompts

Each prompt has exactly one source, shared by every harness:

| Prompt | Source |
| --- | --- |
| Tutor | `shared/tutor.md` |
| Researcher | `shared/researcher.md` |
| Reflect | `shared/reflect.md` |

Edit these to change what the agent says. Keep them harness-neutral: anything about specific tools, commands or limits belongs in a harness's tail.

### How a harness receives them

Each `harnesses/<name>/prompts.tsv` lists the files the installers generate for that harness, one tab-separated row per file:

```
# kind	destination	header	tail
tutor	output-styles/socratic.md	tutor.frontmatter	tutor.tail
```

- **kind**: `tutor`, `researcher` or `reflect` takes the body from `shared/<kind>.md`. `file` copies the header file as it is, with no shared body.
- **destination**: relative to the harness config dir, or to your home when it starts with `~/` (Codex skills go to `~/.agents/skills`).
- **header** and **tail**: files in the same folder, or `-` for no tail. The generated file is the header, a blank line, the body, then a blank line and the tail.
- A `.toml` destination is closed with `'''` after the tail. Its header must end by opening the string, as in `developer_instructions = '''`. The installers refuse to run if a body contains `'''`.
- `{{config_dir}}` anywhere is replaced with the harness's resolved config dir.

A prompt can appear in more than one row. Codex, for example, gets the tutor both as a profile and as a `$socratic` skill.

### Adding a harness

1. Create `harnesses/<name>/` with a `prompts.tsv` and its headers and tails.
2. Add the target to both `install.sh` and `install.ps1`: the target list, the config-dir lookup and the closing message. The two scripts must produce identical files.
3. Add it to the README: the install table, the Use section and the enforcement table.

4. Add its checks to `tests/run.sh`, and its CLI to `.devcontainer/Dockerfile`.

## Testing

`.devcontainer/` is a test bench with every harness CLI, PowerShell and uv. Open the repo in it from VS Code (Dev Containers: Reopen in Container), or run it with plain Docker:

```sh
docker build -t socratic-bench .devcontainer
docker run --rm -v "$PWD:/workspaces/socratic-mode:ro" socratic-bench bash tests/run.sh
```

`tests/run.sh` never touches the repo or your real config: every check installs into its own throwaway HOME. It has three suites:

- **static**:
  - Both installers run for every harness and produce identical files.
  - Every generated file parses: frontmatter YAML, Codex TOML, skill names that match their folders, and no leftover `{{placeholders}}`.
  - Re-installing changes nothing, a locally edited file is kept as `.bak`, and the default target picks up only the harnesses that are present.
- **discover**: each harness CLI reports what it loaded, with no account needed.
  - Claude Code: the init event of `claude -p`.
  - OpenCode: `opencode debug agents`.
  - Codex: `codex debug prompt-input`.
  - Hermes: `hermes skills list`.
  - Pi: the `get_commands` RPC.
  - Copilot: `copilot skill list`.
- **live**: one real Socratic turn per harness, passing when the reply asks something back. OpenCode runs on its free models with no key. The other harnesses run only if their credential is set (`ANTHROPIC_API_KEY`, `OPENAI_API_KEY`, `COPILOT_GITHUB_TOKEN`, `OPENROUTER_API_KEY`), which the dev container forwards from your machine. Pass them with `-e` when you use plain Docker.

`bash tests/run.sh` runs static and discover. Use `bash tests/run.sh live` or `all` for the rest. The live suite is a smoke test for "the mode is active", not a measure of how well a model follows it: that varies between models and between runs.
