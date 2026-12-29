# An image that already holds content where opencode-data puts its symlinks.
FROM mcr.microsoft.com/devcontainers/base:ubuntu
USER vscode
RUN mkdir -p ~/.local/share/opencode && echo from-image > ~/.local/share/opencode/state.json \
    && mkdir -p ~/.config/opencode && echo from-image > ~/.config/opencode/opencode.json
USER root
