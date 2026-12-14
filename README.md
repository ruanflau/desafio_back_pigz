# Pigz: API de lista de tarefas (to-do list)

API REST para organizar as tarefas de uma empresa: listas, tarefas e compartilhamento entre usuários. Feita para o **Desafio 1** do processo seletivo Backend PHP da Orange Labs (Pigz).

**Stack:** PHP 8.2 · Symfony 7.4 · Doctrine ORM · MySQL 8 · Nginx · JWT (LexikJWTAuthenticationBundle) · Swagger (NelmioApiDocBundle) · PHPUnit · Docker

## Pré-requisitos

- Docker e Docker Compose

## Como rodar

```sh
git clone https://github.com/ruanflau/desafio_back_pigz.git
cd desafio_back_pigz
docker-compose up -d
```

Na primeira subida o container `php` instala as dependências, gera as chaves JWT, espera o MySQL, aplica as migrations e cria o administrador inicial, o que pode levar alguns minutos. Para acompanhar:

```sh
docker-compose logs -f php
```

Quando aparecer `Pronto. Aplicação em http://localhost:8080`, teste:

```sh
curl http://localhost:8080/health
# {"status":"ok"}
```

| Serviço    | Endereço                                               |
| ---------- | ------------------------------------------------------ |
| API        | `http://localhost:8080`                                |
| phpMyAdmin | `http://localhost:8081` (usuário `todo`, senha `todo`) |
| MySQL      | `localhost:3306` (banco `todo`)                        |

| Comando                                                                    | O que faz                                                |
| -------------------------------------------------------------------------- | -------------------------------------------------------- |
| `docker-compose up -d`                                                     | Sobe a aplicação                                         |
| `docker-compose logs -f php`                                               | Acompanha a inicialização                                |
| `docker-compose exec php php bin/phpunit`                                  | Roda os testes (usa o banco `todo_test`, criado sozinho) |
| `docker-compose exec php php bin/console app:create-admin <email> <senha>` | Cria outro administrador                                 |
| `docker-compose down`                                                      | Para os containers                                       |

## Endpoints

| Método | Rota                             | Descrição                                         | Acesso                |
| ------ | -------------------------------- | ------------------------------------------------- | --------------------- |
| GET    | `/health`                        | Verifica se a API está no ar                      | Público               |
| POST   | `/api/login`                     | Faz login e devolve o token JWT                   | Público               |
| GET    | `/api/me`                        | Dados do usuário logado                           | Logado                |
| POST   | `/api/users`                     | Cadastra um usuário                               | Admin                 |
| GET    | `/api/lists`                     | Listas que eu criei e as compartilhadas comigo    | Logado                |
| POST   | `/api/lists`                     | Cria uma lista                                    | Logado                |
| GET    | `/api/lists/{id}`                | Detalhes da lista, com as tarefas                 | Dono ou compartilhado |
| DELETE | `/api/lists/{id}`                | Apaga a lista e as tarefas dela                   | Dono                  |
| POST   | `/api/lists/{id}/share`          | Compartilha a lista com outro usuário pelo e-mail | Dono                  |
| POST   | `/api/lists/{id}/tasks`          | Adiciona uma tarefa na lista                      | Dono ou compartilhado |
| PATCH  | `/api/lists/{id}/tasks/{taskId}` | Conclui, reabre ou renomeia a tarefa              | Dono ou compartilhado |
| DELETE | `/api/lists/{id}/tasks/{taskId}` | Remove a tarefa                                   | Dono ou compartilhado |
| GET    | `/api/doc.json`                  | Documentação OpenAPI (Swagger)                    | Público               |

Todas as rotas `/api`, menos o login e a documentação, exigem o header `Authorization: Bearer <token>`. Sem token a resposta é `401`; sem permissão, `403`.

Erros sempre voltam em JSON, no mesmo formato:

```json
{"code": 403, "message": "Acesso negado."}
{"code": 422, "message": "Dados inválidos.", "errors": {"title": "O título é obrigatório."}}
```

## Autenticação

O administrador inicial é criado automaticamente na subida:

| E-mail           | Senha      |
| ---------------- | ---------- |
| `admin@pigz.com` | `admin123` |

Para trocar, defina `ADMIN_EMAIL` e `ADMIN_PASSWORD` no serviço `php` do `docker-compose.yml` antes da primeira subida.

```sh
# 1. Login (guarda o token numa variável)
TOKEN=$(curl -s -X POST http://localhost:8080/api/login \
  -H "Content-Type: application/json" \
  -d '{"email":"admin@pigz.com","password":"admin123"}' | sed -E 's/.*"token":"([^"]+)".*/\1/')

# 2. Cadastrar um usuário (só admin). Envie "admin": true para criar outro admin
curl -X POST http://localhost:8080/api/users \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"email":"ana@pigz.com","password":"senha123"}'
# 201 {"id":2,"email":"ana@pigz.com","roles":["ROLE_USER"],"createdAt":"..."}
```

| Situação                                           | Resposta |
| -------------------------------------------------- | -------- |
| E-mail ou senha errados no login                   | `401`    |
| Usuário comum tentando cadastrar                   | `403`    |
| E-mail já cadastrado                               | `409`    |
| E-mail inválido ou senha com menos de 6 caracteres | `422`    |

## Listas

Quem cria a lista é o dono. O dono pode compartilhar a lista com outros usuários pelo e-mail; quem recebe passa a ver a lista e a mexer nas tarefas. Só o dono apaga e compartilha.

```sh
# Criar uma lista (devolve 201 e o header Location: /api/lists/1)
curl -X POST http://localhost:8080/api/lists \
  -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
  -d '{"title":"Sprint 12"}'

# Compartilhar com a Ana
curl -X POST http://localhost:8080/api/lists/1/share \
  -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
  -d '{"email":"ana@pigz.com"}'

# Ver minhas listas (as minhas e as compartilhadas comigo)
curl http://localhost:8080/api/lists -H "Authorization: Bearer $TOKEN"

# Apagar (204, sem corpo)
curl -X DELETE http://localhost:8080/api/lists/1 -H "Authorization: Bearer $TOKEN"
```

Exemplo de lista devolvida:

```json
{
    "id": 1,
    "title": "Sprint 12",
    "owner": { "id": 1, "email": "admin@pigz.com" },
    "isOwner": true,
    "sharedWith": [{ "id": 2, "email": "ana@pigz.com" }],
    "tasksCount": 0,
    "createdAt": "2026-12-14T14:00:14+00:00",
    "tasks": []
}
```

O campo `tasks` só vem em `GET /api/lists/{id}` e na criação.

| Situação                                          | Resposta |
| ------------------------------------------------- | -------- |
| Lista criada                                      | `201`    |
| Lista apagada                                     | `204`    |
| Título vazio                                      | `422`    |
| Lista de outra pessoa, não compartilhada comigo   | `403`    |
| Quem recebeu a lista tenta apagar ou compartilhar | `403`    |
| Lista não existe                                  | `404`    |
| Compartilhar com e-mail que não existe            | `404`    |
| Compartilhar consigo mesmo                        | `422`    |

## Tarefas

Tarefas ficam dentro de uma lista. O dono e quem recebeu a lista podem adicionar, concluir e remover.

```sh
# Adicionar uma tarefa na lista 1
curl -X POST http://localhost:8080/api/lists/1/tasks \
  -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
  -d '{"title":"Revisar PR"}'
# 201 {"id":1,"title":"Revisar PR","done":false,"completedAt":null,"createdAt":"..."}

# Concluir ({"done": false} reabre; {"title": "..."} renomeia)
curl -X PATCH http://localhost:8080/api/lists/1/tasks/1 \
  -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
  -d '{"done":true}'
# 200 {"id":1,"title":"Revisar PR","done":true,"completedAt":"2026-12-14T14:08:55+00:00",...}

# Remover (204, sem corpo)
curl -X DELETE http://localhost:8080/api/lists/1/tasks/1 -H "Authorization: Bearer $TOKEN"

# Ver a lista com as tarefas
curl http://localhost:8080/api/lists/1 -H "Authorization: Bearer $TOKEN"
```

| Situação                              | Resposta |
| ------------------------------------- | -------- |
| Tarefa criada                         | `201`    |
| Tarefa atualizada                     | `200`    |
| Tarefa removida                       | `204`    |
| Título vazio ou só com espaços        | `422`    |
| `PATCH` sem `done` nem `title`        | `422`    |
| Lista sem acesso                      | `403`    |
| Tarefa não existe ou é de outra lista | `404`    |

## Modelo de dados

```
users 1 ──── N todo_lists 1 ──── N tasks        (dono da lista)
users N ──── N todo_lists via todo_list_shares  (compartilhamento)
```

| Tabela             | Campos principais                                  | Observação                               |
| ------------------ | -------------------------------------------------- | ---------------------------------------- |
| `users`            | id, email (único), roles, password, created_at     | Senha guardada com hash; `roles` em JSON |
| `todo_lists`       | id, title, owner_id, created_at                    | Cada lista tem um dono                   |
| `todo_list_shares` | todo_list_id, user_id                              | Com quem a lista foi compartilhada (N:N) |
| `tasks`            | id, title, done, completed_at, list_id, created_at | Pertence a uma lista                     |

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
│   ├── Api/         ApiPresenter: monta o JSON de usuários, listas e tarefas
│   ├── Command/     app:create-admin (administrador inicial)
│   ├── Controller/  ApiController (base), UserController, TodoListController, TaskController
│   ├── Dto/         Dados de entrada validados (CreateUserRequest, TodoListRequest, UpdateTaskRequest...)
│   ├── Entity/      User, TodoList, Task
│   ├── EventListener/  ApiExceptionListener: erros da API em JSON
│   ├── Repository/  Consultas (ex.: listas que o usuário possui ou recebeu)
│   └── Security/    TodoListVoter: quem pode ver, editar, apagar e compartilhar
├── tests/
│   ├── ApiTestCase.php  Base dos testes: recria o banco e faz login
│   ├── Controller/  Testes funcionais
│   └── Entity/      Testes das regras das entidades
└── docker-compose.yml   php, nginx, mysql e phpmyadmin
```

## Decisões técnicas

- **Inicialização automática:** o `entrypoint.sh` do container `php` faz tudo o que normalmente seria manual (`composer install`, chaves JWT, migrations), para que `docker-compose up -d` baste, como pede o enunciado.
- **Healthcheck no MySQL:** o `php` só sobe quando o banco responde, e o entrypoint ainda confirma a conexão antes das migrations.
- **Chaves JWT fora do Git:** os arquivos `.pem` são gerados no primeiro start e ficam no `.gitignore`.
- **`.gitattributes` com `eol=lf` para `.sh`:** evita que o entrypoint quebre ao clonar no Windows.
- **JWT sem sessão:** o login devolve um token e cada requisição o envia no header. O firewall `api` é `stateless`, o que combina com uma API REST.
- **Cadastro só por admin:** `#[IsGranted('ROLE_ADMIN')]` no `POST /api/users`. O primeiro admin vem do comando `app:create-admin`, que não faz nada se o e-mail já existir e por isso pode rodar a cada subida.
- **Validação com DTO:** `#[MapRequestPayload]` converte o JSON em `CreateUserRequest` e valida antes de chegar no controller, devolvendo `422` com as mensagens.
- **Banco de teste separado:** os testes rodam no `todo_test` e recriam as tabelas a cada teste, então não mexem nos dados de desenvolvimento.
- **Permissões com Voter:** o `TodoListVoter` concentra as regras da lista (ver e editar: dono ou compartilhado; apagar e compartilhar: só o dono). Os controllers só declaram `#[IsGranted(TodoListVoter::DELETE, subject: 'list')]`.
- **Erros em JSON:** o `ApiExceptionListener` transforma qualquer erro em `/api` em `{"code", "message"}`, no mesmo formato que o JWT usa no `401`. Sem ele, o Symfony devolveria uma página HTML.
- **JSON montado à mão:** o `ApiPresenter` decide o que cada resposta expõe (nunca a senha) e evita referências circulares entre lista, tarefa e usuário.
- **Tarefas como sub-recurso:** as rotas ficam em `/api/lists/{id}/tasks`, o que deixa claro que a tarefa pertence à lista e reaproveita a permissão `LIST_EDIT` do Voter. O controller ainda confere se a tarefa é mesmo daquela lista, para ninguém mexer numa tarefa alheia trocando só o id da lista na URL.
- **`PATCH` para atualização parcial:** concluir é mudar um campo da tarefa, então `PATCH {"done": true}` em vez de uma rota separada como `/complete`. O mesmo verbo serve para reabrir e renomear.
- **Títulos sem espaços vazios:** `NotBlank` com `normalizer: 'trim'` recusa títulos como `"   "`.
- **Regras de acesso nas entidades:** `TodoList::canBeAccessedBy()` responde se o usuário é dono ou recebeu a lista, e `Task::setDone()` preenche ou limpa `completed_at`. Assim os controllers ficam enxutos e as regras são testadas sem banco.
- **Compartilhamento como N:N:** uma tabela de ligação simples (`todo_list_shares`) em vez de uma entidade extra, já que não há permissões diferentes por pessoa.

## O que eu faria com mais tempo

- Swagger UI navegável em `/api/doc` (hoje só o JSON em `/api/doc.json`), com exemplos em cada rota.

## Uso de IA no desenvolvimento

Usei o Claude como apoio para planejar as etapas e acelerar o aprendizado de Symfony.

| Área            | Como ajudou                                                                                                                      |
| --------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| Planejamento    | Divisão do desafio em etapas e priorização do essencial                                                                          |
| Docker          | Entrypoint de inicialização, healthcheck do MySQL e `COMPOSER_ALLOW_SUPERUSER` para os plugins do Composer funcionarem como root |
| Modelo de dados | Relacionamentos entre User, TodoList e Task, cascatas de exclusão e testes das entidades                                         |
