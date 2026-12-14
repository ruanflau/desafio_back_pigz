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
