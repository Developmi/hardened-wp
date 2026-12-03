# ==========================================
# Stage 1: PHP Dependencies (Composer)
# ==========================================
FROM composer:2.10@sha256:2cf275428757e5435a667bfc0d038b14520ca02be2b1b70d44a05c8c19e2de48 AS php-builder
WORKDIR /app

COPY composer.json composer.lock ./
RUN composer install \
    --no-dev \
    --no-interaction \
    --prefer-dist \
    --optimize-autoloader \
    --classmap-authoritative \
    --no-scripts

COPY . .
RUN composer dump-autoload --optimize --classmap-authoritative --no-dev

# ==========================================
# Stage 2: Production Image (FrankenPHP)
# ==========================================
FROM dunglas/frankenphp:1-php8.3-alpine@sha256:9da795f599861c7d3ca4fdb265b64b0d051b2de9cacd6387f256ec589654f839

# System security updates & PHP extensions required by WordPress + Bedrock + Acorn
RUN apk upgrade --no-cache busybox busybox-binsh ssl_client openssl libcrypto3 libssl3 curl libcurl libxml2 \
 && install-php-extensions \
    mysqli \
    pdo_mysql \
    gd \
    intl \
    zip \
    opcache \
    exif

# WP-CLI from official WordPress CLI image
COPY --from=wordpress:cli-php8.3@sha256:28fe400705f700be0f48cb7c0c7f3d408a2bff742acc75560076d74183a7f16a /usr/local/bin/wp /usr/local/bin/wp

WORKDIR /app
COPY --from=php-builder /app /app

ENV SERVER_NAME=":8080"

# Copy Caddy configuration (defaults to Caddyfile.example if Caddyfile is absent)
COPY Caddyfile* /etc/frankenphp/
RUN test -f /etc/frankenphp/Caddyfile || cp /etc/frankenphp/Caddyfile.example /etc/frankenphp/Caddyfile

# PHP runtime configuration (.ini overrides)
COPY config/php/ /usr/local/etc/php/conf.d/

# Writable directories and runtime permissions
RUN mkdir -p /app/web/app/uploads /app/web/app/cache /data/caddy /config/caddy \
 && chown -R www-data:www-data /app/web/app/uploads /app/web/app/cache /data /config \
 && chmod 775 /app/web/app/uploads /app/web/app/cache /data /config

# Health check - verify FrankenPHP is serving WordPress
HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
    CMD curl -f http://localhost:8080/healthz || exit 1

LABEL org.opencontainers.image.title="hardened-wp" \
      org.opencontainers.image.description="Hardened, enterprise-grade WordPress distribution built on Roots Bedrock and FrankenPHP" \
      org.opencontainers.image.version="2.0.4" \
      org.opencontainers.image.source="https://github.com/Developmi/hardened-wp" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.authors="Miguel Lozano <miguel@developmi.com>"

USER 82:82
EXPOSE 8080
