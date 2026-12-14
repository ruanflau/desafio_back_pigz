#!/bin/sh
# Etapa 3: rode na pasta do repositório com: sh etapa3.sh
set -e
[ -f composer.json ] || { echo 'Rode este script na pasta do repositório.'; exit 1; }
mkdir -p src/Api src/Security src/EventListener src/Dto src/Controller tests/Controller

cat > src/Api/ApiPresenter.php <<'EOF'
<?php

namespace App\Api;

use App\Entity\Task;
use App\Entity\TodoList;
use App\Entity\User;

/** Converte as entidades no JSON devolvido pela API (sem expor senha) */
final class ApiPresenter
{
    /** @return array<string, mixed> */
    public static function user(User $user): array
    {
        return [
            'id' => $user->getId(),
            'email' => $user->getEmail(),
        ];
    }

    /** @return array<string, mixed> */
    public static function list(TodoList $list, User $viewer, bool $withTasks = false): array
    {
        $data = [
            'id' => $list->getId(),
            'title' => $list->getTitle(),
            'owner' => self::user($list->getOwner()),
            'isOwner' => $list->isOwnedBy($viewer),
            'sharedWith' => array_map(self::user(...), $list->getSharedWith()->getValues()),
            'tasksCount' => $list->getTasks()->count(),
            'createdAt' => $list->getCreatedAt()->format(\DATE_ATOM),
        ];

        if ($withTasks) {
            $data['tasks'] = array_map(self::task(...), $list->getTasks()->getValues());
        }

        return $data;
    }

    /** @return array<string, mixed> */
    public static function task(Task $task): array
    {
        return [
            'id' => $task->getId(),
            'title' => $task->getTitle(),
            'done' => $task->isDone(),
            'completedAt' => $task->getCompletedAt()?->format(\DATE_ATOM),
            'createdAt' => $task->getCreatedAt()->format(\DATE_ATOM),
        ];
    }
}
EOF

cat > src/Security/TodoListVoter.php <<'EOF'
<?php

namespace App\Security;

use App\Entity\TodoList;
use App\Entity\User;
use Symfony\Component\Security\Core\Authentication\Token\TokenInterface;
use Symfony\Component\Security\Core\Authorization\Voter\Vote;
use Symfony\Component\Security\Core\Authorization\Voter\Voter;

/**
 * Quem pode fazer o quê numa lista:
 * - VIEW / EDIT (ver, mexer nas tarefas): dono ou quem recebeu a lista
 * - DELETE / SHARE (apagar, compartilhar): só o dono
 *
 * @extends Voter<string, TodoList>
 */
final class TodoListVoter extends Voter
{
    public const VIEW = 'LIST_VIEW';
    public const EDIT = 'LIST_EDIT';
    public const DELETE = 'LIST_DELETE';
    public const SHARE = 'LIST_SHARE';

    protected function supports(string $attribute, mixed $subject): bool
    {
        return $subject instanceof TodoList
            && in_array($attribute, [self::VIEW, self::EDIT, self::DELETE, self::SHARE], true);
    }

    protected function voteOnAttribute(string $attribute, mixed $subject, TokenInterface $token, ?Vote $vote = null): bool
    {
        $user = $token->getUser();
        if (!$user instanceof User) {
            return false;
        }

        return match ($attribute) {
            self::VIEW, self::EDIT => $subject->canBeAccessedBy($user),
            self::DELETE, self::SHARE => $subject->isOwnedBy($user),
            default => false,
        };
    }
}
EOF

cat > src/EventListener/ApiExceptionListener.php <<'EOF'
<?php

namespace App\EventListener;

use Symfony\Component\EventDispatcher\Attribute\AsEventListener;
use Symfony\Component\HttpFoundation\JsonResponse;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\HttpKernel\Event\ExceptionEvent;
use Symfony\Component\HttpKernel\Exception\HttpExceptionInterface;
use Symfony\Component\HttpKernel\KernelEvents;
use Symfony\Component\Validator\Exception\ValidationFailedException;

/**
 * Toda resposta de erro em /api sai em JSON, no mesmo formato do JWT:
 * {"code": 404, "message": "..."} e, nos erros de validação, "errors": {"campo": "mensagem"}.
 */
#[AsEventListener(event: KernelEvents::EXCEPTION)]
final class ApiExceptionListener
{
    private const MESSAGES = [
        Response::HTTP_FORBIDDEN => 'Acesso negado.',
        Response::HTTP_NOT_FOUND => 'Recurso não encontrado.',
        Response::HTTP_METHOD_NOT_ALLOWED => 'Método não permitido.',
        Response::HTTP_UNPROCESSABLE_ENTITY => 'Dados inválidos.',
    ];

    public function __invoke(ExceptionEvent $event): void
    {
        if (!str_starts_with($event->getRequest()->getPathInfo(), '/api')) {
            return;
        }

        $exception = $event->getThrowable();

        if (!$exception instanceof HttpExceptionInterface) {
            // Erro inesperado: sem detalhes internos na resposta
            $event->setResponse($this->json(
                ['code' => 500, 'message' => 'Erro interno no servidor.'],
                Response::HTTP_INTERNAL_SERVER_ERROR,
            ));

            return;
        }

        $status = $exception->getStatusCode();
        $data = ['code' => $status, 'message' => $this->message($exception, $status)];

        // Erros de validação do #[MapRequestPayload]: lista campo => mensagem
        $previous = $exception->getPrevious();
        if ($previous instanceof ValidationFailedException) {
            $data['message'] = self::MESSAGES[Response::HTTP_UNPROCESSABLE_ENTITY];
            foreach ($previous->getViolations() as $violation) {
                $data['errors'][$violation->getPropertyPath()] = $violation->getMessage();
            }
        }

        $event->setResponse($this->json($data, $status, $exception->getHeaders()));
    }

    /**
     * @param array<string, mixed>  $data
     * @param array<string, string> $headers
     */
    private function json(array $data, int $status, array $headers = []): JsonResponse
    {
        $response = new JsonResponse($data, $status, $headers);
        $response->setEncodingOptions(JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);

        return $response;
    }

    /** Mensagens dos nossos controllers passam; as genéricas do Symfony são traduzidas */
    private function message(HttpExceptionInterface $exception, int $status): string
    {
        $message = $exception->getMessage();
        $generic = '' === $message
            || str_starts_with($message, 'Access Denied')
            || str_contains($message, 'object not found')
            || str_starts_with($message, 'No route found');

        return $generic ? (self::MESSAGES[$status] ?? Response::$statusTexts[$status] ?? 'Erro.') : $message;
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
        #[Assert\NotBlank(message: 'O título é obrigatório.')]
        #[Assert\Length(max: 255, maxMessage: 'O título pode ter no máximo {{ limit }} caracteres.')]
        public readonly string $title = '',
    ) {
    }
}
EOF

cat > src/Dto/ShareListRequest.php <<'EOF'
<?php

namespace App\Dto;

use Symfony\Component\Validator\Constraints as Assert;

/** Corpo do POST /api/lists/{id}/share */
final class ShareListRequest
{
    public function __construct(
        #[Assert\NotBlank(message: 'O e-mail é obrigatório.')]
        #[Assert\Email(message: 'E-mail inválido.')]
        public readonly string $email = '',
    ) {
    }
}
EOF

cat > src/Controller/ApiController.php <<'EOF'
<?php

namespace App\Controller;

use Symfony\Bundle\FrameworkBundle\Controller\AbstractController;
use Symfony\Component\HttpFoundation\JsonResponse;

/** Base dos controllers da API: JSON com acentos e barras sem escape */
abstract class ApiController extends AbstractController
{
    protected function json(mixed $data, int $status = 200, array $headers = [], array $context = []): JsonResponse
    {
        $context['json_encode_options'] ??= JsonResponse::DEFAULT_ENCODING_OPTIONS | \JSON_UNESCAPED_UNICODE | \JSON_UNESCAPED_SLASHES;

        return parent::json($data, $status, $headers, $context);
    }
}
EOF

cat > src/Controller/TodoListController.php <<'EOF'
<?php

namespace App\Controller;

use App\Api\ApiPresenter;
use App\Dto\ShareListRequest;
use App\Dto\TodoListRequest;
use App\Entity\TodoList;
use App\Entity\User;
use App\Repository\TodoListRepository;
use App\Repository\UserRepository;
use App\Security\TodoListVoter;
use Doctrine\ORM\EntityManagerInterface;
use Symfony\Component\HttpFoundation\JsonResponse;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\HttpKernel\Attribute\MapRequestPayload;
use Symfony\Component\HttpKernel\Exception\NotFoundHttpException;
use Symfony\Component\HttpKernel\Exception\UnprocessableEntityHttpException;
use Symfony\Component\Routing\Attribute\Route;
use Symfony\Component\Security\Http\Attribute\CurrentUser;
use Symfony\Component\Security\Http\Attribute\IsGranted;

#[Route('/api/lists')]
final class TodoListController extends ApiController
{
    public function __construct(private readonly EntityManagerInterface $em)
    {
    }

    /** Listas que eu criei e as que foram compartilhadas comigo */
    #[Route('', name: 'api_lists_index', methods: ['GET'])]
    public function index(#[CurrentUser] User $user, TodoListRepository $lists): JsonResponse
    {
        return $this->json(array_map(
            fn (TodoList $list) => ApiPresenter::list($list, $user),
            $lists->findAccessibleBy($user),
        ));
    }

    /** Cria uma lista; quem cria é o dono */
    #[Route('', name: 'api_lists_create', methods: ['POST'])]
    public function create(#[CurrentUser] User $user, #[MapRequestPayload] TodoListRequest $data): JsonResponse
    {
        $list = new TodoList(trim($data->title), $user);
        $this->em->persist($list);
        $this->em->flush();

        return $this->json(
            ApiPresenter::list($list, $user, withTasks: true),
            Response::HTTP_CREATED,
            ['Location' => $this->generateUrl('api_lists_show', ['id' => $list->getId()])],
        );
    }

    /** Detalhes da lista com as tarefas */
    #[Route('/{id}', name: 'api_lists_show', requirements: ['id' => '\d+'], methods: ['GET'])]
    #[IsGranted(TodoListVoter::VIEW, subject: 'list')]
    public function show(TodoList $list, #[CurrentUser] User $user): JsonResponse
    {
        return $this->json(ApiPresenter::list($list, $user, withTasks: true));
    }

    /** Apaga a lista e as tarefas dela (só o dono) */
    #[Route('/{id}', name: 'api_lists_delete', requirements: ['id' => '\d+'], methods: ['DELETE'])]
    #[IsGranted(TodoListVoter::DELETE, subject: 'list')]
    public function delete(TodoList $list): Response
    {
        $this->em->remove($list);
        $this->em->flush();

        return new Response(null, Response::HTTP_NO_CONTENT);
    }

    /** Compartilha a lista com outro usuário pelo e-mail (só o dono) */
    #[Route('/{id}/share', name: 'api_lists_share', requirements: ['id' => '\d+'], methods: ['POST'])]
    #[IsGranted(TodoListVoter::SHARE, subject: 'list')]
    public function share(
        TodoList $list,
        #[CurrentUser] User $user,
        #[MapRequestPayload] ShareListRequest $data,
        UserRepository $users,
    ): JsonResponse {
        $target = $users->findOneByEmail($data->email);
        if (null === $target) {
            throw new NotFoundHttpException('Usuário não encontrado.');
        }
        if ($list->isOwnedBy($target)) {
            throw new UnprocessableEntityHttpException('Você já é o dono desta lista.');
        }

        $list->shareWith($target);
        $this->em->flush();

        return $this->json(ApiPresenter::list($list, $user));
    }
}
EOF

cat > src/Controller/UserController.php <<'EOF'
<?php

namespace App\Controller;

use App\Dto\CreateUserRequest;
use App\Entity\User;
use App\Repository\UserRepository;
use Doctrine\ORM\EntityManagerInterface;
use Symfony\Component\HttpFoundation\JsonResponse;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\HttpKernel\Attribute\MapRequestPayload;
use Symfony\Component\HttpKernel\Exception\ConflictHttpException;
use Symfony\Component\PasswordHasher\Hasher\UserPasswordHasherInterface;
use Symfony\Component\Routing\Attribute\Route;
use Symfony\Component\Security\Http\Attribute\CurrentUser;
use Symfony\Component\Security\Http\Attribute\IsGranted;

#[Route('/api')]
final class UserController extends ApiController
{
    /** Dados do usuário logado (útil para conferir o token) */
    #[Route('/me', name: 'api_me', methods: ['GET'])]
    public function me(#[CurrentUser] User $user): JsonResponse
    {
        return $this->json(self::toArray($user));
    }

    /** Só administradores cadastram usuários */
    #[Route('/users', name: 'api_users_create', methods: ['POST'])]
    #[IsGranted(User::ROLE_ADMIN)]
    public function create(
        #[MapRequestPayload] CreateUserRequest $data,
        UserRepository $users,
        UserPasswordHasherInterface $hasher,
        EntityManagerInterface $em,
    ): JsonResponse {
        if ($users->findOneByEmail($data->email)) {
            throw new ConflictHttpException('Já existe um usuário com este e-mail.');
        }

        $user = (new User())
            ->setEmail($data->email)
            ->setRoles($data->admin ? [User::ROLE_ADMIN] : []);
        $user->setPassword($hasher->hashPassword($user, $data->password));

        $em->persist($user);
        $em->flush();

        return $this->json(self::toArray($user), Response::HTTP_CREATED);
    }

    /** @return array<string, mixed> */
    public static function toArray(User $user): array
    {
        return [
            'id' => $user->getId(),
            'email' => $user->getEmail(),
            'roles' => $user->getRoles(),
            'createdAt' => $user->getCreatedAt()->format(\DATE_ATOM),
        ];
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
| 4. Tarefas | Adicionar, concluir e remover tarefas | ⏳ Pendente |

## Requisitos do desafio

- [x] Criar uma lista
- [x] Compartilhar uma lista
- [x] Deletar uma lista
- [ ] Adicionar tarefas na lista
- [ ] Concluir tarefas na lista
- [ ] Remover uma tarefa
- [x] Somente pessoas autorizadas podem cadastrar outros usuários
- [ ] Arquitetura e comunicação API REST / RESTful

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

Quem cria a lista é o dono. O dono pode compartilhar a lista com outros usuários pelo e-mail; quem recebe passa a ver a lista e, na próxima etapa, a mexer nas tarefas. Só o dono apaga e compartilha.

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
│   ├── Controller/  ApiController (base), UserController, TodoListController
│   ├── Dto/         Dados de entrada validados (CreateUserRequest, TodoListRequest...)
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
| Autenticação | Configuração do firewall JWT, comando do admin inicial e testes funcionais do login e do cadastro |
| Listas | Voter de permissões, padronização dos erros em JSON e testes de acesso entre usuários |
EOF

git add -A
git commit -q -m "feat(lists): criar, ver, compartilhar e deletar listas com erros padronizados em JSON"
git log --oneline -1
echo "Etapa 3 aplicada."
