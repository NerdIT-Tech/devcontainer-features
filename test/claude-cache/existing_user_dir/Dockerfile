# An image that already holds content where claude-cache puts its symlink.
FROM mcr.microsoft.com/devcontainers/base:ubuntu
USER vscode
RUN mkdir -p ~/.claude && echo from-image > ~/.claude/settings.json
USER root
