# unrealircd/Dockerfile
FROM alpine:3.20 AS builder

# Install build dependencies
RUN apk update && apk add --no-cache \
    build-base \
    openssl \
    openssl-dev \
    pcre2-dev \
    c-ares-dev \
    curl-dev \
    wget \
    argon2-dev \
    libsodium-dev \
    jansson-dev

# Create unrealircd user
RUN adduser -D unrealircd

# Create the installation directory with proper ownership FIRST
RUN mkdir -p /opt/unrealircd && \
    chown -R unrealircd:unrealircd /opt/unrealircd

# Download and extract as root, then fix ownership
WORKDIR /tmp
RUN wget https://www.unrealircd.org/unrealircd4/unrealircd-6.1.5.tar.gz && \
    tar -xzf unrealircd-6.1.5.tar.gz && \
    chown -R unrealircd:unrealircd /tmp/unrealircd-6.1.5

# Switch to unrealircd user for building
USER unrealircd
WORKDIR /tmp/unrealircd-6.1.5

# Configure UnrealIRCd with the correct installation paths
RUN ./Config \
    --with-showlistmodes \
    --enable-ssl \
    --enable-libcurl \
    --with-nick-history=2000 \
    --with-sendq=3000000 \
    --with-bufferpool=18 \
    --with-hostname=localhost \
    --with-listen=6667 \
    --with-prefix=/home/unrealircd/unrealircd \
    --with-modulesdir=/home/unrealircd/unrealircd/modules \
    --with-logdir=/home/unrealircd/unrealircd/logs \
    --with-cachedir=/home/unrealircd/unrealircd/cache \
    --with-datadir=/home/unrealircd/unrealircd/data \
    --with-docdir=/home/unrealircd/unrealircd/doc \
    --with-tmpdir=/home/unrealircd/unrealircd/tmp \
    --with-privatelibdir=/home/unrealircd/unrealircd/lib \
    --with-bindir=/home/unrealircd/unrealircd/bin \
    --with-scriptdir=/home/unrealircd/unrealircd

# Confirm Makefile created
RUN test -f Makefile && echo "Makefile created successfully" || (echo "ERROR: No Makefile created" && exit 1)

# Build (as unrealircd user)
RUN echo "=== Starting build (make) ===" && \
    make V=1 2>&1 | tee make.log

# Switch to root to run installer
USER root
RUN echo "=== Running make install ===" && \
    make install 2>&1 | tee make-install.log || true && \
    chown -R unrealircd:unrealircd /home/unrealircd/unrealircd && \
    echo "=== Install complete ===" && ls -la /home/unrealircd/unrealircd | sed -n '1,200p'

# Drop the key ./Config generated at build time: the entrypoint makes one per deployment
RUN rm -f /home/unrealircd/unrealircd/conf/tls/server.*.pem

# Runtime stage
FROM alpine:3.20

# Install runtime dependencies
RUN apk update && apk add --no-cache \
    openssl \
    pcre2 \
    c-ares \
    curl \
    ca-certificates \
    netcat-openbsd \
    su-exec \
    bash \
    argon2-libs \
    libsodium \
    jansson \
    procps \
    file

# Create unrealircd user
RUN adduser -D -s /bin/false unrealircd

# Copy built application from builder stage
COPY --from=builder /home/unrealircd/unrealircd /home/unrealircd/unrealircd

# Set ownership
RUN chown -R unrealircd:unrealircd /home/unrealircd/unrealircd

# Create directory structure and set permissions
RUN mkdir -p /home/unrealircd/unrealircd/conf /home/unrealircd/unrealircd/logs /home/unrealircd/unrealircd/data /home/unrealircd/unrealircd/cache /home/unrealircd/unrealircd/tmp && \
    chown -R unrealircd:unrealircd /home/unrealircd/unrealircd

# Backup the original conf directory so we can copy system files when needed
RUN cp -r /home/unrealircd/unrealircd/conf /tmp/original_conf

# Verify the binary exists
RUN if [ -x /home/unrealircd/unrealircd/unrealircd ]; then \
        echo "SUCCESS: UnrealIRCd wrapper script found"; \
    else \
        echo "FAILED: UnrealIRCd not found" && ls -la /home/unrealircd/unrealircd && exit 1; \
    fi

# Create volume mount points
VOLUME ["/home/unrealircd/unrealircd/conf", "/home/unrealircd/unrealircd/logs", "/home/unrealircd/unrealircd/data"]

# Copy entrypoint script
COPY docker-entrypoint.sh /usr/local/bin/
RUN chmod +x /usr/local/bin/docker-entrypoint.sh

WORKDIR /home/unrealircd/unrealircd

EXPOSE 6667 6697

ENTRYPOINT ["/usr/local/bin/docker-entrypoint.sh"]
CMD ["start"]
