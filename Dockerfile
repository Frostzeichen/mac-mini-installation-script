# Dockerfile — Linux test harness for install.sh.
#
# The real target is a Mac Mini (macOS), but Docker images are Linux, so this
# can't run the macOS install path. Instead it runs install.sh in TEST_MODE:
# the heavy/Mac-specific steps are skipped, while IP detection and the ntfy
# notification run for real — letting you verify the flow before touching the Mac.

# Debian-based slim image (gives us apt + bash). Any small Debian/Ubuntu base works.
FROM python:3.11-slim-bullseye

LABEL maintainer="Tim's Mac Mini project"

# bash for the script, curl for ollama/ntfy/ngrok HTTP, iproute2 for IP detection,
# zstd because the Ollama Linux installer ships zstd-compressed artifacts.
RUN apt-get update && \
    apt-get install -y --no-install-recommends bash curl ca-certificates iproute2 zstd && \
    rm -rf /var/lib/apt/lists/*

# Install the ngrok agent so the tunnel step can be exercised for real in the
# Linux test (the Mac install path uses its own ngrok via Homebrew/download).
RUN curl -fsSL https://bin.equinox.io/c/bNyj1mQVY4c/ngrok-v3-stable-linux-amd64.tgz \
      | tar -xz -C /usr/local/bin ngrok && \
    chmod +x /usr/local/bin/ngrok

WORKDIR /app

COPY install.sh .
RUN chmod +x install.sh

# Safe-by-default for a test image: skip the heavy steps unless overridden.
ENV TEST_MODE=1 \
    NTFY_TOPIC=tims-mac-mini-ntfy

CMD ["bash", "install.sh"]
