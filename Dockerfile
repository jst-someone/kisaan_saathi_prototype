# Stage 1: Build Flutter Web UI
FROM ghcr.io/cirruslabs/flutter:stable AS web-builder

WORKDIR /app
RUN flutter precache --web
COPY pubspec.yaml analysis_options.yaml ./
RUN flutter pub get

COPY lib ./lib
COPY web ./web
RUN flutter build web --release --no-tree-shake-icons

# Stage 2: Compile Dart Backend Server (self-contained binary on Debian bookworm)
FROM dart:stable AS server-builder

WORKDIR /app
COPY bin ./bin
RUN dart compile exe bin/server.dart -o /app/server

# Stage 3: Minimal Zero-Config Runtime
FROM debian:bookworm-slim

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY --from=server-builder /app/server /app/server
COPY --from=web-builder /app/build/web /app/build/web

ENV PORT=8080
ENV GEMINI_MODEL=gemini-3.1-flash-lite

EXPOSE 8080

CMD ["/app/server"]
