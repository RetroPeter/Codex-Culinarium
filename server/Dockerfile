# Baut den Codex Culinarium Server samt Weboberfläche und packt beides in ein minimales Image ohne Shell.
# Kontext ist das Wurzelverzeichnis des Repos: docker build -f server/Dockerfile .
# Für amd64 und arm64. Gebaut wird immer auf dem eigenen Rechner (BUILDPLATFORM), nichts läuft emuliert.

# Die Weboberfläche ist für jede Plattform dieselbe und entsteht deshalb nur einmal.
# Flutter fest auf die Version, mit der die App entwickelt wird (pubspec.lock passt dazu)
FROM --platform=$BUILDPLATFORM debian:bookworm-slim AS web
ARG FLUTTER_VERSION=3.50.4
RUN apt-get update && apt-get install -y --no-install-recommends git curl unzip xz-utils ca-certificates \
    && rm -rf /var/lib/apt/lists/* \
    && git clone --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git /flutter
ENV PATH="/flutter/bin:$PATH"
RUN flutter --disable-analytics && flutter config --no-cli-animations && flutter precache --web
WORKDIR /app
COPY app/pubspec.yaml app/pubspec.lock ./
RUN flutter pub get
COPY app ./
# Ohne CDN: Schriften und CanvasKit kommen vom eigenen Server, nichts von Google
RUN flutter build web --release --no-web-resources-cdn --no-wasm-dry-run

FROM --platform=$BUILDPLATFORM rust:1-bookworm AS build
ARG BUILDARCH
ARG TARGETARCH
WORKDIR /src
# Rust-Ziel der Plattform, für die das Image gedacht ist. Weicht sie vom eigenen Rechner ab, braucht
# es den passenden C-Compiler dazu (SQLite und die Verschlüsselung enthalten C-Code).
RUN case "$TARGETARCH" in \
      amd64) echo x86_64-unknown-linux-gnu ;; \
      arm64) echo aarch64-unknown-linux-gnu ;; \
      *) echo "Plattform '$TARGETARCH' wird nicht unterstützt" >&2; exit 1 ;; \
    esac > /target \
    && rustup target add "$(cat /target)" \
    && if [ "$BUILDARCH" != "$TARGETARCH" ]; then \
         [ "$TARGETARCH" = arm64 ] || { echo "Von $BUILDARCH nach $TARGETARCH wird nicht übersetzt" >&2; exit 1; }; \
         apt-get update \
         && apt-get install -y --no-install-recommends gcc-aarch64-linux-gnu libc6-dev-arm64-cross \
         && rm -rf /var/lib/apt/lists/*; \
       fi
ENV CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_LINKER=aarch64-linux-gnu-gcc \
    CC_aarch64_unknown_linux_gnu=aarch64-linux-gnu-gcc
# Abhängigkeiten zuerst holen, damit sie im Cache bleiben, solange sich Cargo.lock nicht ändert.
COPY server/Cargo.toml server/Cargo.lock ./
RUN mkdir src && echo "fn main() {}" > src/main.rs && touch src/lib.rs \
    && cargo fetch --locked --target "$(cat /target)"
COPY server/migrations migrations
COPY server/src src
RUN cargo build --release --locked --target "$(cat /target)" \
    && cp "target/$(cat /target)/release/culinarium-server" /culinarium-server

# distroless: nur glibc und Zertifikate, kein Paketmanager, keine Shell.
FROM gcr.io/distroless/cc-debian12:nonroot
COPY --from=build /culinarium-server /culinarium-server
COPY --from=web /app/build/web /web
ENV CULINARIUM_DATA=/data \
    CULINARIUM_WEB=/web \
    CULINARIUM_BIND=0.0.0.0:4040
EXPOSE 4040
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 CMD ["/culinarium-server", "healthcheck"]
ENTRYPOINT ["/culinarium-server"]
