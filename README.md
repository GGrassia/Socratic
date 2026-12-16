# Socratic mode

Maieutic behavior for [Claude Code](https://code.claude.com), [OpenCode ≥ 2.x](https://opencode.ai), [Codex](https://developers.openai.com/codex), [Hermes](https://hermes-agent.nousresearch.com), [Pi](https://pi.dev), [GitHub Copilot](https://github.com/features/copilot) (CLI, VS Code and Visual Studio 2026) and [Microsoft 365 Copilot](https://www.microsoft.com/microsoft-365/copilot) following this study from [Stanford](https://scale.stanford.edu/ai/repository/beyond-automation-socratic-ai-epistemic-agency-and-implications-emergence-orchestrated-multi-agent-learning-architectures).
Instead of answering directly, the agent pushes you to reason and reach the answer yourself, with a ~~cheeky and insufferable~~ thought-provoking tone.

## BUT WHY???
If you're tired of having a sycophantic muppet regurgitating text and making references only it can understand, resulting in an eldritch wall of text you will fry your brain trying to decipher, this is the skill for you.
Money-back guarantee! (It's free.)

This is my personal answer for ai-assisted learning and is what I would try to give to junior devs if I had any to manage.
It's also a good response to shadow AI in my opinion, better to provide a tool that helps you learn rather than let the employees paste code randomly in a free chatbot.

## Grounding
The agent will check your code, the documentation and the web, then guides you to answers with questions, provocations and sources to read yourself.
But why stop there? Use it on research. Use it to decide which furniture you'd like in your basement!
Would not advise using it on what to wear, you are already stunning, you little critter you, stop second guessing yourself.

## Disclaimer
Yes this was made with AI, duh, this does not mean it was haphazardly slopped and left unread. I specifically reviewed it, edited it and later tuned with socratic mode itself to reason on the problems.
Yes, I plan to iterate on the skill, manually, some more.
Yes, I am actively using this.

## Contributing
Contributions are welcome. They will take some time as I won't delegate revisions to an agent, please disclose if you have used AI and how.

## Install

Nothing extra to install: the scripts use only bash and the standard Unix tools on macOS / Linux, and PowerShell 5.1 or newer on Windows.

macOS / Linux:

```sh
./install.sh            # every harness whose config dir already exists
./install.sh claude     # one harness: claude, opencode, codex, hermes, pi or copilot
```

Windows (PowerShell):

```powershell
.\install.ps1           # every harness whose config dir already exists
.\install.ps1 codex     # one harness: claude, opencode, codex, hermes, pi or copilot
# if scripts are blocked: powershell -ExecutionPolicy Bypass -File .\install.ps1
```

| Harness | Installs to |
| --- | --- |
| Claude Code | `$CLAUDE_CONFIG_DIR`, or `~/.claude` |
| OpenCode | `$XDG_CONFIG_HOME/opencode`, or `~/.config/opencode` |
| Codex | `$CODEX_HOME`, or `~/.codex`; skills in `~/.agents/skills` |
| Hermes | `$HERMES_HOME`, or `~/.hermes` (native Windows: `%LOCALAPPDATA%\hermes`) |
| Pi | `$PI_CODING_AGENT_DIR`, or `~/.pi/agent` |
| GitHub Copilot | `$COPILOT_HOME`, or `~/.copilot` (CLI and VS Code); Visual Studio agent in `~/.github/agents` |

Every install creates `~/socratic-journal/` for `/reflect` entries. Re-run the installer to update. If you edited an installed file, the installer keeps your version as `<file>.bak` before overwriting it.

### Microsoft 365 Copilot (Copilot Chat)

Microsoft 365 Copilot takes a skill package instead of writing into a local config dir. Build the ZIP:

```sh
python3 package-m365.py   # writes dist/m365/socratic.zip
```

Upload it in [Microsoft 365 Copilot](https://copilot.cloud.microsoft/chat): **Plugins → Add → Upload**, or **Home → right-click Agents → More agents → Add → Upload skill**. Skills in Copilot Chat need a Microsoft Copilot (Premium) licence and permission to open Agents & Skills. Pick the **socratic** skill and ask your question; say `socratic off` to leave, or `reflect` to get a journal entry to paste into your own journal.

## Use

**Claude Code**
- Persistent: `/config` → Output style → **Socratic**. Takes effect after `/clear` or in a new session.
- Mid-conversation: `/socratic` to enter, `/socratic off` to leave.

**OpenCode**
- Press Tab to switch to the **socratic** agent.
- Web search needs `OPENCODE_ENABLE_EXA=1` unless you use OpenCode Zen models. Without it, the agent falls back to fetching documentation URLs.

**Codex**
- Persistent: `codex --profile socratic`. The profile runs in a read-only sandbox, so Codex asks before writing the journal entry. It sets `developer_instructions`, so it replaces any `developer_instructions` you have in `config.toml` for that session.
- Mid-conversation: `$socratic` to enter, `$socratic off` to leave. This keeps your current sandbox, so here "don't modify files" is an instruction only.
- `/reflect` is `$reflect`. Both skills are explicit-only: Codex never picks them on its own.

**Hermes**
- `/socratic` to enter, `/socratic off` to leave. Start a new session after installing.
- The researcher runs through `delegate_task`. Hermes children take no persona, so the tutor passes them the `socratic-researcher` skill as context.

**Pi**
- `/socratic` to enter, `/socratic off` to leave (or `/skill:socratic`).
- Pi has no web tools out of the box. Add web search through MCP or an extension, or the tutor tells you it couldn't check the web and relies on your code and the sources you give it.

**GitHub Copilot**
- CLI: `/agent` → **socratic**, or `copilot --agent socratic`. Mid-conversation: `/socratic` to enter, `/socratic off` to leave.
- VS Code: pick the **socratic** agent in the chat agent picker, or use `/socratic`. It needs the Copilot agent harness, which reads `~/.copilot`. The deprecated Local harness keeps user agents in VS Code's profile storage instead.
- Visual Studio 2026 (18.5 or later; Visual Studio 2022 has none of this): pick **socratic** in the agent picker, or type `@socratic`. Visual Studio reads user agents from `~/.github/agents` (configurable in Tools → Options → GitHub → Copilot). It has no documented subagents, so the tutor does the research itself, as on Pi. Skills activate on their own there, so ask it to reflect rather than relying on `/reflect`.
- The researcher is a hidden custom agent (`user-invocable: false`) limited to the `read`, `search` and `web` tools. The CLI and VS Code delegate to it as a subagent.

**Microsoft 365 Copilot**
- Install the ZIP from `package-m365.py` as a personal skill in Copilot Chat. Select **socratic** explicitly or let Copilot pick it when relevant. Say `socratic off` to leave.
- It has no shell, local files or subagents, so the tutor does the research itself with the web and any files you share. `reflect` gives you the journal entry in a code block to keep yourself (or to save to OneDrive/SharePoint if a file tool is available).

**All:** `/reflect` asks you three questions about the session and saves your answers to `~/socratic-journal/`.

### Pi and the researcher: help wanted

Pi has no built-in subagents, so it can't run the private researcher the way the other harnesses do. For now, on Pi:

- If you install Pi's [example `subagent` extension](https://github.com/earendil-works/pi/tree/main/packages/coding-agent/examples/extensions/subagent), the tutor delegates to the `socratic-researcher` agent the installer puts in `~/.pi/agent/agents/`, limited to `read, grep, find, ls`. I haven't tested this path yet.
- Otherwise the tutor does the research itself, in the same session, following the same protocol. That works, but it is weaker. The answer key isn't really private, because Pi shows you its tool calls and results. The research also eats into the tutor's context.

A small first-party Pi extension that runs the researcher as a separate, read-only `pi` process would close the gap. If you'd like to build it, contributions are very welcome: open an issue first so we can agree on the shape.

## How it works

1. You describe the problem in a line or two *(Important!)*.
2. A private researcher subagent verifies the answer in code, docs and the web, and builds an answer key with exact sources.
3. Meanwhile, the main agent asks you to describe what you think is happening and why. This offers you the fantastic rubber-ducking approach to the problem, I'd bet this is 80% of the value of this.
4. Once the key is in, it steers with one question at a time, using a hint ladder: question → focus → a source to read → mechanism → parallel example → answer with sources. Say "hint" to climb a rung; ask for the answer twice and you get it (don't do it man, just don't do it).

It *should* never feign ignorance, say something false to test you, and *shouldn't* do the work for you. How firmly "never touch your files" is enforced depends on the harness:

| Harness | Enforcement |
| --- | --- |
| OpenCode | The agent's permissions block file edits, except for the journal. Every shell command asks for approval except `git status`, `git diff` and `ls`. |
| Codex | `--profile socratic` runs in a read-only sandbox. `$socratic` mid-conversation is instruction only. |
| Claude Code | Instruction only: output styles can't restrict tools. |
| Hermes | Instruction only: delegated children inherit the parent's tools. Hermes' own approvals still apply to dangerous commands. |
| Pi | Instruction only: Pi has no permission system. |
| GitHub Copilot | The researcher's `tools` list leaves out edit and shell. The tutor keeps edit for the journal, so for it this is an instruction. The CLI still asks before writes and shell commands unless you allowed them. |
| Microsoft 365 Copilot | Instruction only: there are no shell, filesystem or subagent tools in Copilot Chat, and no local journal path. |

## Layout

```
shared/              the prompts, one copy each
  tutor.md           the mode itself
  researcher.md      private researcher
  reflect.md         /reflect
harnesses/<name>/    how each harness receives them
  prompts.tsv        where each prompt goes, and which header and tail wrap it
  *.frontmatter, *.header, *.tail, ...   harness-specific pieces
tests/               the test bench, run inside .devcontainer/
package-m365.py      builds the Microsoft 365 Copilot skill ZIP from shared/ and harnesses/m365-copilot/
```

The installers assemble each harness's files from `shared/` and the pieces in `harnesses/<name>/`, then copy them into place. See [CONTRIBUTING.md](CONTRIBUTING.md) for the manifest format. `package-m365.py` uses the same pieces for Microsoft 365 Copilot's skill ZIP.

## Notes

- Several harnesses read each other's skill folders. OpenCode loads `~/.claude/skills`, Pi and Copilot also read `~/.agents/skills`, where the Codex skills live, and Visual Studio and VS Code's Claude harness read `~/.claude/skills`. With several harnesses installed you may see another harness's `socratic` or `reflect` skill too. They fall back reasonably, but you may prefer to hide them in that harness's config.
- The installer writes the resolved config path into the files that need it (Claude Code's `/socratic` skill, Pi's `/socratic` prompt and tutor skill, the Visual Studio agent). If you move the config dir, re-run the installer.

## Background

Based on Degen & Asanov (2025), [*Beyond Automation: Socratic AI, Epistemic Agency, and the Implications of the Emergence of Orchestrated Multi-Agent Learning Architectures*](https://arxiv.org/abs/2508.05116). In that study, students using a Socratic AI tutor reported significantly more support for critical, independent and reflective thinking than students using an uninstructed chatbot.

Keep the evidence in proportion: the study measured *perceived* support, over a short task, with 65 pre-service teachers, in biology research design. The researcher subagent, source hints, provocations and journal are design extrapolations, not tested findings.

## License

Apache 2.0, see [LICENSE](LICENSE). Commercial use is fine. If you modify it and redistribute it, keep the [NOTICE](NOTICE) and say which files you changed.
