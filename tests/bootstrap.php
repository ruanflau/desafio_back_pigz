<?php

use Symfony\Component\Dotenv\Dotenv;

require dirname(__DIR__).'/vendor/autoload.php';

if (method_exists(Dotenv::class, 'bootEnv')) {
    (new Dotenv())->bootEnv(dirname(__DIR__).'/.env');
}

if ($_SERVER['APP_DEBUG']) {
    umask(0000);
}

// Cria o banco de teste (todo_test) se ainda não existir
if ('test' === ($_SERVER['APP_ENV'] ?? null)) {
    passthru(sprintf('php "%s/bin/console" doctrine:database:create --if-not-exists --env=test -q', dirname(__DIR__)));
}
