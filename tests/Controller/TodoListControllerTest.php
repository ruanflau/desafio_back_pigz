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
