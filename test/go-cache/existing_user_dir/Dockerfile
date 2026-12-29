# An image that already holds content where go-cache puts its symlinks.
FROM mcr.microsoft.com/devcontainers/base:ubuntu
USER vscode
RUN mkdir -p ~/.cache/go-build && echo from-image > ~/.cache/go-build/entry \
    && mkdir -p ~/go/pkg && echo from-image > ~/go/pkg/entry
USER root
