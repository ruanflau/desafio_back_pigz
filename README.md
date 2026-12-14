# Pigz: API de lista de tarefas (to-do list)

API REST para organizar as tarefas de uma empresa: listas, tarefas e compartilhamento entre usuários. Feita para o **Desafio 1** do processo seletivo Backend PHP da Orange Labs (Pigz).

**Stack:** PHP 8.2 · Symfony 7.4 · Doctrine ORM · MySQL 8 · Nginx · JWT (LexikJWTAuthenticationBundle) · Swagger (NelmioApiDocBundle) · PHPUnit · Docker

## Status

| Etapa | O que entrega | Situação |
|---|---|---|
| 0. Ambiente | `docker-compose up -d` sobe tudo na porta 8080 | ✅ Concluída |
| 1. Modelo de dados | Entidades User, TodoList e Task | ✅ Concluída |
| 2. Autenticação | Login JWT e cadastro de usuários só por admin | ⏳ Pendente |
| 3. Listas | Criar, compartilhar e deletar listas | ⏳ Pendente |
| 4. Tarefas | Adicionar, concluir e remover tarefas | ⏳ Pendente |

## Requisitos do desafio

- [ ] Criar uma lista
- [ ] Compartilhar uma lista
- [ ] Deletar uma lista
- [ ] Adicionar tarefas na lista
- [ ] Concluir tarefas na lista
- [ ] Remover uma tarefa
- [ ] Somente pessoas autorizadas podem cadastrar outros usuários
- [ ] Arquitetura e comunicação API REST / RESTful

## Pré-requisitos

- Docker e Docker Compose

## Como rodar

```sh
git clone https://github.com/ruanflau/desafio_back_pigz.git
cd desafio_back_pigz
docker-compose up -d
```

Na primeira subida o container `php` instala as dependências, gera as chaves JWT, espera o MySQL e aplica as migrations, o que pode levar alguns minutos. Para acompanhar:

```sh
docker-compose logs -f php
```

Quando aparecer `Pronto. Aplicação em http://localhost:8080`, teste:

```sh
curl http://localhost:8080/health
# {"status":"ok"}
```

| Serviço | Endereço |
|---|---|
| API | `http://localhost:8080` |
| phpMyAdmin | `http://localhost:8081` (usuário `todo`, senha `todo`) |
| MySQL | `localhost:3306` (banco `todo`) |

| Comando | O que faz |
|---|---|
| `docker-compose up -d` | Sobe a aplicação |
| `docker-compose logs -f php` | Acompanha a inicialização |
| `docker-compose exec php php bin/phpunit` | Roda os testes |
| `docker-compose down` | Para os containers |

## Endpoints

| Método | Rota | Descrição | Acesso |
|---|---|---|---|
| GET | `/health` | Verifica se a API está no ar | Público |

## Modelo de dados

```
users 1 ──── N todo_lists 1 ──── N tasks        (dono da lista)
users N ──── N todo_lists via todo_list_shares  (compartilhamento)
```

| Tabela | Campos principais | Observação |
|---|---|---|
| `users` | id, email (único), roles, password, created_at | Senha guardada com hash; `roles` em JSON |
| `todo_lists` | id, title, owner_id, created_at | Cada lista tem um dono |
| `todo_list_shares` | todo_list_id, user_id | Com quem a lista foi compartilhada (N:N) |
| `tasks` | id, title, done, completed_at, list_id, created_at | Pertence a uma lista |

Apagar uma lista apaga as tarefas e os compartilhamentos dela (`ON DELETE CASCADE`).

## Estrutura

```
├── config/          Configuração do Symfony (segurança, JWT, Doctrine, Swagger)
├── docker/
│   ├── nginx/       default.conf: encaminha as requisições para o php-fpm
│   └── php/         Dockerfile e entrypoint.sh (inicialização automática)
├── migrations/      Migrations do Doctrine
├── public/          index.php (ponto de entrada)
├── src/
│   ├── Controller/  HealthController
│   ├── Entity/      User, TodoList, Task
│   └── Repository/  Consultas (ex.: listas que o usuário possui ou recebeu)
├── tests/
│   ├── Controller/  Testes funcionais
│   └── Entity/      Testes das regras das entidades
└── docker-compose.yml   php, nginx, mysql e phpmyadmin
```

## Decisões técnicas

- **Inicialização automática:** o `entrypoint.sh` do container `php` faz tudo o que normalmente seria manual (`composer install`, chaves JWT, migrations), para que `docker-compose up -d` baste, como pede o enunciado.
- **Healthcheck no MySQL:** o `php` só sobe quando o banco responde, e o entrypoint ainda confirma a conexão antes das migrations.
- **Chaves JWT fora do Git:** os arquivos `.pem` são gerados no primeiro start e ficam no `.gitignore`.
- **`.gitattributes` com `eol=lf` para `.sh`:** evita que o entrypoint quebre ao clonar no Windows.
- **Regras de acesso nas entidades:** `TodoList::canBeAccessedBy()` responde se o usuário é dono ou recebeu a lista, e `Task::setDone()` preenche ou limpa `completed_at`. Assim os controllers ficam enxutos e as regras são testadas sem banco.
- **Compartilhamento como N:N:** uma tabela de ligação simples (`todo_list_shares`) em vez de uma entidade extra, já que não há permissões diferentes por pessoa.
- **Commits semânticos:** padrão `tipo(escopo): descrição` (`feat`, `fix`, `build`, `docs`, `test`).

## Uso de IA no desenvolvimento

Usei o Claude como apoio para planejar as etapas e acelerar o aprendizado de Symfony.

| Área | Como ajudou |
|---|---|
| Planejamento | Divisão do desafio em etapas e priorização do essencial |
| Docker | Entrypoint de inicialização, healthcheck do MySQL e `COMPOSER_ALLOW_SUPERUSER` para os plugins do Composer funcionarem como root |
| Modelo de dados | Relacionamentos entre User, TodoList e Task, cascatas de exclusão e testes das entidades |
