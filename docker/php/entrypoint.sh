#!/bin/sh
set -e

cd /var/www/html

echo "[entrypoint] Instalando dependências..."
composer install --no-interaction --prefer-dist --no-progress

echo "[entrypoint] Gerando chaves JWT (se não existirem)..."
php bin/console lexik:jwt:generate-keypair --skip-if-exists

echo "[entrypoint] Aguardando o banco de dados..."
until php bin/console dbal:run-sql "SELECT 1" > /dev/null 2>&1; do
    sleep 2
done

echo "[entrypoint] Aplicando migrations..."
php bin/console doctrine:migrations:migrate --no-interaction --allow-no-migration

echo "[entrypoint] Criando administrador inicial (se não existir)..."
php bin/console app:create-admin "${ADMIN_EMAIL:-admin@pigz.com}" "${ADMIN_PASSWORD:-admin123}"

# O console roda como root; o php-fpm roda como www-data e precisa ler/escrever aqui
chown -R www-data:www-data var config/jwt

echo "[entrypoint] Pronto. Aplicação em http://localhost:8080"
exec "$@"
