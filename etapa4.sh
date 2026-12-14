#!/bin/sh
# Etapa 4: rode na pasta do repositório com: sh etapa4.sh
set -e
[ -f composer.json ] || { echo 'Rode este script na pasta do repositório.'; exit 1; }
mkdir -p src/Dto src/Controller tests/Controller

cat > src/Dto/CreateTaskRequest.php <<'EOF'
<?php

namespace App\Dto;

use Symfony\Component\Validator\Constraints as Assert;

/** Corpo do POST /api/lists/{id}/tasks */
final class CreateTaskRequest
{
    public function __construct(
        #[Assert\NotBlank(message: 'O título é obrigatório.', normalizer: 'trim')]
        #[Assert\Length(max: 255, maxMessage: 'O título pode ter no máximo {{ limit }} caracteres.')]
        public readonly string $title = '',
    ) {
    }
}
EOF

cat > src/Dto/UpdateTaskRequest.php <<'EOF'
<?php

namespace App\Dto;

use Symfony\Component\Validator\Constraints as Assert;

/**
 * Corpo do PATCH /api/lists/{id}/tasks/{taskId}: envie só o que quer mudar.
 * {"done": true} conclui, {"done": false} reabre, {"title": "..."} renomeia.
 */
final class UpdateTaskRequest
{
    public function __construct(
        public readonly ?bool $done = null,

        #[Assert\NotBlank(message: 'O título não pode ficar vazio.', allowNull: true, normalizer: 'trim')]
        #[Assert\Length(max: 255, maxMessage: 'O título pode ter no máximo {{ limit }} caracteres.')]
        public readonly ?string $title = null,
    ) {
    }

    #[Assert\IsTrue(message: 'Envie "done" e/ou "title".')]
    public function isNotEmpty(): bool
    {
        return null !== $this->done || null !== $this->title;
    }
}
EOF

cat > src/Dto/TodoListRequest.php <<'EOF'
<?php

namespace App\Dto;

use Symfony\Component\Validator\Constraints as Assert;

/** Corpo do POST /api/lists */
final class TodoListRequest
{
    public function __construct(
        #[Assert\NotBlank(message: 'O título é obrigatório.', normalizer: 'trim')]
        #[Assert\Length(max: 255, maxMessage: 'O título pode ter no máximo {{ limit }} caracteres.')]
        public readonly string $title = '',
    ) {
    }
}
EOF

cat > src/Controller/TaskController.php <<'EOF'
<?php

namespace App\Controller;

use App\Api\ApiPresenter;
use App\Dto\CreateTaskRequest;
use App\Dto\UpdateTaskRequest;
use App\Entity\Task;
use App\Entity\TodoList;
use App\Security\TodoListVoter;
use Doctrine\ORM\EntityManagerInterface;
use Symfony\Bridge\Doctrine\Attribute\MapEntity;
use Symfony\Component\HttpFoundation\JsonResponse;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\HttpKernel\Attribute\MapRequestPayload;
use Symfony\Component\HttpKernel\Exception\NotFoundHttpException;
use Symfony\Component\Routing\Attribute\Route;
use Symfony\Component\Security\Http\Attribute\IsGranted;

/**
 * Tarefas ficam dentro de uma lista. Dono e quem recebeu a lista podem
 * adicionar, concluir e remover (permissão LIST_EDIT do TodoListVoter).
 */
#[Route('/api/lists/{id}/tasks', requirements: ['id' => '\d+'])]
#[IsGranted(TodoListVoter::EDIT, subject: 'list')]
final class TaskController extends ApiController
{
    public function __construct(private readonly EntityManagerInterface $em)
    {
    }

    /** Adiciona uma tarefa na lista */
    #[Route('', name: 'api_tasks_create', methods: ['POST'])]
    public function create(
        #[MapEntity(id: 'id')] TodoList $list,
        #[MapRequestPayload] CreateTaskRequest $data,
    ): JsonResponse {
        $task = new Task(trim($data->title), $list);
        $this->em->persist($task);
        $this->em->flush();

        return $this->json(
            ApiPresenter::task($task),
            Response::HTTP_CREATED,
            ['Location' => $this->generateUrl('api_lists_show', ['id' => $list->getId()])],
        );
    }

    /** Conclui, reabre ou renomeia a tarefa */
    #[Route('/{taskId}', name: 'api_tasks_update', requirements: ['taskId' => '\d+'], methods: ['PATCH'])]
    public function update(
        #[MapEntity(id: 'id')] TodoList $list,
        #[MapEntity(id: 'taskId')] Task $task,
        #[MapRequestPayload] UpdateTaskRequest $data,
    ): JsonResponse {
        $this->assertTaskBelongsToList($task, $list);

        if (null !== $data->done) {
            $task->setDone($data->done);
        }
        if (null !== $data->title) {
            $task->setTitle(trim($data->title));
        }
        $this->em->flush();

        return $this->json(ApiPresenter::task($task));
    }

    /** Remove a tarefa */
    #[Route('/{taskId}', name: 'api_tasks_delete', requirements: ['taskId' => '\d+'], methods: ['DELETE'])]
    public function delete(
        #[MapEntity(id: 'id')] TodoList $list,
        #[MapEntity(id: 'taskId')] Task $task,
    ): Response {
        $this->assertTaskBelongsToList($task, $list);

        $list->removeTask($task);
        $this->em->flush();

        return new Response(null, Response::HTTP_NO_CONTENT);
    }

    /** Impede mexer numa tarefa de outra lista trocando só o id da lista na URL */
    private function assertTaskBelongsToList(Task $task, TodoList $list): void
    {
        if ($task->getList() !== $list) {
            throw new NotFoundHttpException();
        }
    }
}
EOF

cat > tests/Controller/TaskControllerTest.php <<'EOF'
<?php

namespace App\Tests\Controller;

use App\Tests\ApiTestCase;

final class TaskControllerTest extends ApiTestCase
{
    private string $ana;
    private string $bia;
    private string $caio;
    private int $listId;

    protected function setUp(): void
    {
        parent::setUp();
        $this->createUser('ana@pigz.com');
        $this->createUser('bia@pigz.com');
        $this->createUser('caio@pigz.com');
        $this->ana = $this->login('ana@pigz.com');
        $this->bia = $this->login('bia@pigz.com');
        $this->caio = $this->login('caio@pigz.com');

        // Lista da Ana, compartilhada com a Bia; o Caio não tem acesso
        $this->listId = $this->requestJson('POST', '/api/lists', ['title' => 'Sprint'], $this->ana)['id'];
        $this->requestJson('POST', "/api/lists/{$this->listId}/share", ['email' => 'bia@pigz.com'], $this->ana);
    }

    private function criarTarefa(string $title = 'Revisar PR', ?string $token = null): int
    {
        $data = $this->requestJson('POST', "/api/lists/{$this->listId}/tasks", ['title' => $title], $token ?? $this->ana);
        self::assertResponseStatusCodeSame(201);

        return $data['id'];
    }

    public function testAdicionarTarefa(): void
    {
        $data = $this->requestJson('POST', "/api/lists/{$this->listId}/tasks", ['title' => 'Revisar PR'], $this->ana);

        self::assertResponseStatusCodeSame(201);
        self::assertSame('Revisar PR', $data['title']);
        self::assertFalse($data['done']);
        self::assertNull($data['completedAt']);

        $lista = $this->requestJson('GET', "/api/lists/{$this->listId}", null, $this->ana);
        self::assertSame(1, $lista['tasksCount']);
        self::assertSame('Revisar PR', $lista['tasks'][0]['title']);
    }

    public function testTarefaSemTituloRetorna422(): void
    {
        $data = $this->requestJson('POST', "/api/lists/{$this->listId}/tasks", ['title' => ' '], $this->ana);

        self::assertResponseStatusCodeSame(422);
        self::assertArrayHasKey('title', $data['errors']);
    }

    public function testConcluirEReabrirTarefa(): void
    {
        $id = $this->criarTarefa();

        $data = $this->requestJson('PATCH', "/api/lists/{$this->listId}/tasks/$id", ['done' => true], $this->ana);
        self::assertResponseIsSuccessful();
        self::assertTrue($data['done']);
        self::assertNotNull($data['completedAt']);

        $data = $this->requestJson('PATCH', "/api/lists/{$this->listId}/tasks/$id", ['done' => false], $this->ana);
        self::assertFalse($data['done']);
        self::assertNull($data['completedAt']);
    }

    public function testRenomearTarefa(): void
    {
        $id = $this->criarTarefa();

        $data = $this->requestJson('PATCH', "/api/lists/{$this->listId}/tasks/$id", ['title' => 'Revisar PR #42'], $this->ana);

        self::assertResponseIsSuccessful();
        self::assertSame('Revisar PR #42', $data['title']);
    }

    public function testPatchVazioRetorna422(): void
    {
        $id = $this->criarTarefa();

        $this->requestJson('PATCH', "/api/lists/{$this->listId}/tasks/$id", [], $this->ana);

        self::assertResponseStatusCodeSame(422);
    }

    public function testRemoverTarefa(): void
    {
        $id = $this->criarTarefa();

        $this->requestJson('DELETE', "/api/lists/{$this->listId}/tasks/$id", null, $this->ana);
        self::assertResponseStatusCodeSame(204);

        $lista = $this->requestJson('GET', "/api/lists/{$this->listId}", null, $this->ana);
        self::assertSame(0, $lista['tasksCount']);
    }

    public function testQuemRecebeuAListaMexeNasTarefas(): void
    {
        $id = $this->criarTarefa('Tarefa da Bia', $this->bia);

        $this->requestJson('PATCH', "/api/lists/{$this->listId}/tasks/$id", ['done' => true], $this->bia);
        self::assertResponseIsSuccessful();

        $this->requestJson('DELETE', "/api/lists/{$this->listId}/tasks/$id", null, $this->bia);
        self::assertResponseStatusCodeSame(204);
    }

    public function testQuemNaoTemAcessoNaoMexeNasTarefas(): void
    {
        $id = $this->criarTarefa();

        $this->requestJson('POST', "/api/lists/{$this->listId}/tasks", ['title' => 'Intrusa'], $this->caio);
        self::assertResponseStatusCodeSame(403);

        $this->requestJson('PATCH', "/api/lists/{$this->listId}/tasks/$id", ['done' => true], $this->caio);
        self::assertResponseStatusCodeSame(403);

        $this->requestJson('DELETE', "/api/lists/{$this->listId}/tasks/$id", null, $this->caio);
        self::assertResponseStatusCodeSame(403);
    }

    public function testTarefaDeOutraListaRetorna404(): void
    {
        $id = $this->criarTarefa();
        $outraLista = $this->requestJson('POST', '/api/lists', ['title' => 'Outra'], $this->ana)['id'];

        $this->requestJson('PATCH', "/api/lists/$outraLista/tasks/$id", ['done' => true], $this->ana);

        self::assertResponseStatusCodeSame(404);
    }

    public function testApagarListaApagaAsTarefas(): void
    {
        $id = $this->criarTarefa();

        $this->requestJson('DELETE', "/api/lists/{$this->listId}", null, $this->ana);
        self::assertResponseStatusCodeSame(204);

        $this->requestJson('PATCH', "/api/lists/{$this->listId}/tasks/$id", ['done' => true], $this->ana);
        self::assertResponseStatusCodeSame(404);
    }
}
EOF

cat > tests/Controller/TodoListControllerTest.php <<'EOF'
<?php

namespace App\Tests\Controller;

use App\Tests\ApiTestCase;

final class TodoListControllerTest extends ApiTestCase
{
    private string $ana;
    private string $bia;

    protected function setUp(): void
    {
        parent::setUp();
        $this->createUser('ana@pigz.com');
        $this->createUser('bia@pigz.com');
        $this->ana = $this->login('ana@pigz.com');
        $this->bia = $this->login('bia@pigz.com');
    }

    private function criarLista(string $title = 'Mercado'): int
    {
        $data = $this->requestJson('POST', '/api/lists', ['title' => $title], $this->ana);
        self::assertResponseStatusCodeSame(201);

        return $data['id'];
    }

    public function testCriarLista(): void
    {
        $data = $this->requestJson('POST', '/api/lists', ['title' => 'Mercado'], $this->ana);

        self::assertResponseStatusCodeSame(201);
        self::assertResponseHeaderSame('Location', '/api/lists/'.$data['id']);
        self::assertSame('Mercado', $data['title']);
        self::assertSame('ana@pigz.com', $data['owner']['email']);
        self::assertTrue($data['isOwner']);
        self::assertSame([], $data['tasks']);
    }

    public function testCriarListaSemTituloRetorna422(): void
    {
        $data = $this->requestJson('POST', '/api/lists', ['title' => ''], $this->ana);

        self::assertResponseStatusCodeSame(422);
        self::assertSame('O título é obrigatório.', $data['errors']['title']);
    }

    public function testTituloSoComEspacosRetorna422(): void
    {
        $this->requestJson('POST', '/api/lists', ['title' => '   '], $this->ana);

        self::assertResponseStatusCodeSame(422);
    }

    public function testListasExigemLogin(): void
    {
        $this->requestJson('GET', '/api/lists');

        self::assertResponseStatusCodeSame(401);
    }

    public function testCadaUmVeSoAsSuasListas(): void
    {
        $this->criarLista();

        self::assertCount(1, $this->requestJson('GET', '/api/lists', null, $this->ana));
        self::assertCount(0, $this->requestJson('GET', '/api/lists', null, $this->bia));
    }

    public function testOutroUsuarioNaoVeListaNaoCompartilhada(): void
    {
        $id = $this->criarLista();

        $data = $this->requestJson('GET', '/api/lists/'.$id, null, $this->bia);

        self::assertResponseStatusCodeSame(403);
        self::assertSame(['code' => 403, 'message' => 'Acesso negado.'], $data);
    }

    public function testListaInexistenteRetorna404(): void
    {
        $data = $this->requestJson('GET', '/api/lists/999', null, $this->ana);

        self::assertResponseStatusCodeSame(404);
        self::assertSame(['code' => 404, 'message' => 'Recurso não encontrado.'], $data);
    }

    public function testCompartilharDaAcessoAoOutroUsuario(): void
    {
        $id = $this->criarLista();

        $data = $this->requestJson('POST', "/api/lists/$id/share", ['email' => 'bia@pigz.com'], $this->ana);
        self::assertResponseIsSuccessful();
        self::assertSame('bia@pigz.com', $data['sharedWith'][0]['email']);

        $lists = $this->requestJson('GET', '/api/lists', null, $this->bia);
        self::assertCount(1, $lists);
        self::assertFalse($lists[0]['isOwner']);

        $this->requestJson('GET', '/api/lists/'.$id, null, $this->bia);
        self::assertResponseIsSuccessful();
    }

    public function testSoODonoCompartilha(): void
    {
        $id = $this->criarLista();
        $this->requestJson('POST', "/api/lists/$id/share", ['email' => 'bia@pigz.com'], $this->ana);

        $this->requestJson('POST', "/api/lists/$id/share", ['email' => 'ana@pigz.com'], $this->bia);

        self::assertResponseStatusCodeSame(403);
    }

    public function testCompartilharComEmailInexistenteRetorna404(): void
    {
        $id = $this->criarLista();

        $data = $this->requestJson('POST', "/api/lists/$id/share", ['email' => 'ninguem@pigz.com'], $this->ana);

        self::assertResponseStatusCodeSame(404);
        self::assertSame('Usuário não encontrado.', $data['message']);
    }

    public function testCompartilharConsigoMesmoRetorna422(): void
    {
        $id = $this->criarLista();

        $this->requestJson('POST', "/api/lists/$id/share", ['email' => 'ana@pigz.com'], $this->ana);

        self::assertResponseStatusCodeSame(422);
    }

    public function testDonoDeletaLista(): void
    {
        $id = $this->criarLista();

        $this->requestJson('DELETE', '/api/lists/'.$id, null, $this->ana);
        self::assertResponseStatusCodeSame(204);

        $this->requestJson('GET', '/api/lists/'.$id, null, $this->ana);
        self::assertResponseStatusCodeSame(404);
    }

    public function testQuemRecebeuNaoDeletaLista(): void
    {
        $id = $this->criarLista();
        $this->requestJson('POST', "/api/lists/$id/share", ['email' => 'bia@pigz.com'], $this->ana);

        $this->requestJson('DELETE', '/api/lists/'.$id, null, $this->bia);

        self::assertResponseStatusCodeSame(403);
    }
}
EOF

cat > README.md <<'EOF'
# Pigz: API de lista de tarefas (to-do list)

API REST para organizar as tarefas de uma empresa: listas, tarefas e compartilhamento entre usuários. Feita para o **Desafio 1** do processo seletivo Backend PHP da Orange Labs (Pigz).

**Stack:** PHP 8.2 · Symfony 7.4 · Doctrine ORM · MySQL 8 · Nginx · JWT (LexikJWTAuthenticationBundle) · Swagger (NelmioApiDocBundle) · PHPUnit · Docker

## Status

| Etapa | O que entrega | Situação |
|---|---|---|
| 0. Ambiente | `docker-compose up -d` sobe tudo na porta 8080 | ✅ Concluída |
| 1. Modelo de dados | Entidades User, TodoList e Task | ✅ Concluída |
| 2. Autenticação | Login JWT e cadastro de usuários só por admin | ✅ Concluída |
| 3. Listas | Criar, compartilhar e deletar listas | ✅ Concluída |
| 4. Tarefas | Adicionar, concluir e remover tarefas | ✅ Concluída |

## Requisitos do desafio

- [x] Criar uma lista
- [x] Compartilhar uma lista
- [x] Deletar uma lista
- [x] Adicionar tarefas na lista
- [x] Concluir tarefas na lista
- [x] Remover uma tarefa
- [x] Somente pessoas autorizadas podem cadastrar outros usuários
- [x] Arquitetura e comunicação API REST / RESTful (recursos aninhados, verbos HTTP, status codes, JSON, sem sessão)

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

| Serviço | Endereço |
|---|---|
| API | `http://localhost:8080` |
| phpMyAdmin | `http://localhost:8081` (usuário `todo`, senha `todo`) |
| MySQL | `localhost:3306` (banco `todo`) |

| Comando | O que faz |
|---|---|
| `docker-compose up -d` | Sobe a aplicação |
| `docker-compose logs -f php` | Acompanha a inicialização |
| `docker-compose exec php php bin/phpunit` | Roda os testes (usa o banco `todo_test`, criado sozinho) |
| `docker-compose exec php php bin/console app:create-admin <email> <senha>` | Cria outro administrador |
| `docker-compose down` | Para os containers |

## Endpoints

| Método | Rota | Descrição | Acesso |
|---|---|---|---|
| GET | `/health` | Verifica se a API está no ar | Público |
| POST | `/api/login` | Faz login e devolve o token JWT | Público |
| GET | `/api/me` | Dados do usuário logado | Logado |
| POST | `/api/users` | Cadastra um usuário | Admin |
| GET | `/api/lists` | Listas que eu criei e as compartilhadas comigo | Logado |
| POST | `/api/lists` | Cria uma lista | Logado |
| GET | `/api/lists/{id}` | Detalhes da lista, com as tarefas | Dono ou compartilhado |
| DELETE | `/api/lists/{id}` | Apaga a lista e as tarefas dela | Dono |
| POST | `/api/lists/{id}/share` | Compartilha a lista com outro usuário pelo e-mail | Dono |
| POST | `/api/lists/{id}/tasks` | Adiciona uma tarefa na lista | Dono ou compartilhado |
| PATCH | `/api/lists/{id}/tasks/{taskId}` | Conclui, reabre ou renomeia a tarefa | Dono ou compartilhado |
| DELETE | `/api/lists/{id}/tasks/{taskId}` | Remove a tarefa | Dono ou compartilhado |
| GET | `/api/doc.json` | Documentação OpenAPI (Swagger) | Público |

Todas as rotas `/api`, menos o login e a documentação, exigem o header `Authorization: Bearer <token>`. Sem token a resposta é `401`; sem permissão, `403`.

Erros sempre voltam em JSON, no mesmo formato:

```json
{"code": 403, "message": "Acesso negado."}
{"code": 422, "message": "Dados inválidos.", "errors": {"title": "O título é obrigatório."}}
```

## Autenticação

O administrador inicial é criado automaticamente na subida:

| E-mail | Senha |
|---|---|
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

| Situação | Resposta |
|---|---|
| E-mail ou senha errados no login | `401` |
| Usuário comum tentando cadastrar | `403` |
| E-mail já cadastrado | `409` |
| E-mail inválido ou senha com menos de 6 caracteres | `422` |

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
  "owner": {"id": 1, "email": "admin@pigz.com"},
  "isOwner": true,
  "sharedWith": [{"id": 2, "email": "ana@pigz.com"}],
  "tasksCount": 0,
  "createdAt": "2026-12-14T14:00:14+00:00",
  "tasks": []
}
```

O campo `tasks` só vem em `GET /api/lists/{id}` e na criação.

| Situação | Resposta |
|---|---|
| Lista criada | `201` |
| Lista apagada | `204` |
| Título vazio | `422` |
| Lista de outra pessoa, não compartilhada comigo | `403` |
| Quem recebeu a lista tenta apagar ou compartilhar | `403` |
| Lista não existe | `404` |
| Compartilhar com e-mail que não existe | `404` |
| Compartilhar consigo mesmo | `422` |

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

| Situação | Resposta |
|---|---|
| Tarefa criada | `201` |
| Tarefa atualizada | `200` |
| Tarefa removida | `204` |
| Título vazio ou só com espaços | `422` |
| `PATCH` sem `done` nem `title` | `422` |
| Lista sem acesso | `403` |
| Tarefa não existe ou é de outra lista | `404` |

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
- **Commits semânticos:** padrão `tipo(escopo): descrição` (`feat`, `fix`, `build`, `docs`, `test`).

## O que eu faria com mais tempo

- Swagger UI navegável em `/api/doc` (hoje só o JSON em `/api/doc.json`), com exemplos em cada rota.
- Desfazer compartilhamento (`DELETE /api/lists/{id}/share/{userId}`) e renomear lista (`PATCH /api/lists/{id}`).
- Paginação em `GET /api/lists`.
- CI no GitHub Actions rodando os testes a cada push.

## Uso de IA no desenvolvimento

Usei o Claude como apoio para planejar as etapas e acelerar o aprendizado de Symfony.

| Área | Como ajudou |
|---|---|
| Planejamento | Divisão do desafio em etapas e priorização do essencial |
| Docker | Entrypoint de inicialização, healthcheck do MySQL e `COMPOSER_ALLOW_SUPERUSER` para os plugins do Composer funcionarem como root |
| Modelo de dados | Relacionamentos entre User, TodoList e Task, cascatas de exclusão e testes das entidades |
| Autenticação | Configuração do firewall JWT, comando do admin inicial e testes funcionais do login e do cadastro |
| Listas | Voter de permissões, padronização dos erros em JSON e testes de acesso entre usuários |
| Tarefas | Rotas aninhadas, `PATCH` parcial, validação de títulos só com espaços e testes de acesso às tarefas |
EOF

git add -A
git commit -q -m "feat(tasks): adicionar, concluir e remover tarefas das listas"
git log --oneline -1
echo "Etapa 4 aplicada."
