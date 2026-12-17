# Composer stage
FROM composer:2 AS composer

# Build the app
FROM php:8.3-apache

# hadolint ignore=DL3008
RUN apt-get update -o Acquire::Retries=3 && \
    apt-get install -y --no-install-recommends \
        unzip \
        libzip-dev && \
    docker-php-ext-install pdo_mysql opcache zip && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/*

# Enable AutoProfile for PHP
COPY status.conf /etc/apache2/mods-available/status.conf

RUN echo "instana.enable_auto_profile=1" \
      > /usr/local/etc/php/conf.d/zzz-instana-extras.ini && \
    a2enmod rewrite && \
    a2enmod status

WORKDIR /var/www/html

COPY html/ /var/www/html

COPY --from=composer /usr/bin/composer /usr/bin/composer

# Install dependencies and configure permissions
RUN composer install && \
    rm -rf /var/www/var/* && \
    chown -R www-data:www-data /var/www && \
    chmod -R 777 /var/www