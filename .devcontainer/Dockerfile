# Test bench for Socratic mode: every supported harness CLI, plus PowerShell so both
# installers run on the same machine. See tests/README.md.
FROM node:22-bookworm

ARG DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl git jq less sudo wget \
 && wget -q https://packages.microsoft.com/config/debian/12/packages-microsoft-prod.deb \
 && dpkg -i packages-microsoft-prod.deb && rm packages-microsoft-prod.deb \
 && apt-get update && apt-get install -y --no-install-recommends powershell \
 && rm -rf /var/lib/apt/lists/* \
 && echo 'node ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/node

# Harnesses distributed on npm. @opencode/cli is OpenCode 2; opencode-ai is still 1.x.
RUN npm install -g \
      @anthropic-ai/claude-code \
      @opencode/cli \
      @openai/codex \
      @github/copilot \
      @earendil-works/pi-coding-agent \
 && npm cache clean --force

USER node
ENV PATH=/home/node/.local/bin:$PATH

RUN curl -LsSf https://astral.sh/uv/install.sh | sh

# Hermes ships its own installer. Keep its code outside ~/.hermes, so tests can point
# HERMES_HOME at a throwaway directory without losing the program.
RUN curl -fsSL https://hermes-agent.nousresearch.com/install.sh \
      | bash -s -- --non-interactive --skip-browser --dir /home/node/.local/share/hermes-agent \
 && (command -v hermes || ls /home/node/.local/bin)

WORKDIR /workspaces/socratic-mode
