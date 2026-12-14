<?php

namespace App\Tests\Controller;

use App\Tests\ApiTestCase;

final class UserControllerTest extends ApiTestCase
{
    public function testLoginDevolveToken(): void
    {
        $this->createUser('ana@pigz.com');

        self::assertNotEmpty($this->login('ana@pigz.com'));
    }

    public function testLoginComSenhaErradaRetorna401(): void
    {
        $this->createUser('ana@pigz.com');

        $this->requestJson('POST', '/api/login', ['email' => 'ana@pigz.com', 'password' => 'errada']);

        self::assertResponseStatusCodeSame(401);
    }

    public function testRotaProtegidaExigeToken(): void
    {
        $this->requestJson('GET', '/api/me');

        self::assertResponseStatusCodeSame(401);
    }

    public function testMeRetornaUsuarioLogado(): void
    {
        $this->createUser('ana@pigz.com');
        $token = $this->login('ana@pigz.com');

        $data = $this->requestJson('GET', '/api/me', null, $token);

        self::assertResponseIsSuccessful();
        self::assertSame('ana@pigz.com', $data['email']);
    }

    public function testAdminCadastraUsuarioQueConsegueLogar(): void
    {
        $this->createUser('admin@pigz.com', admin: true);
        $token = $this->login('admin@pigz.com');

        $data = $this->requestJson('POST', '/api/users', ['email' => 'Bia@Pigz.com', 'password' => 'senha123'], $token);

        self::assertResponseStatusCodeSame(201);
        self::assertSame('bia@pigz.com', $data['email']);
        self::assertSame(['ROLE_USER'], $data['roles']);
        self::assertNotEmpty($this->login('bia@pigz.com'));
    }

    public function testUsuarioComumNaoCadastraUsuarios(): void
    {
        $this->createUser('ana@pigz.com');
        $token = $this->login('ana@pigz.com');

        $this->requestJson('POST', '/api/users', ['email' => 'bia@pigz.com', 'password' => 'senha123'], $token);

        self::assertResponseStatusCodeSame(403);
    }

    public function testEmailDuplicadoRetorna409(): void
    {
        $this->createUser('admin@pigz.com', admin: true);
        $this->createUser('bia@pigz.com');
        $token = $this->login('admin@pigz.com');

        $this->requestJson('POST', '/api/users', ['email' => 'bia@pigz.com', 'password' => 'senha123'], $token);

        self::assertResponseStatusCodeSame(409);
    }

    public function testDadosInvalidosRetornam422(): void
    {
        $this->createUser('admin@pigz.com', admin: true);
        $token = $this->login('admin@pigz.com');

        $this->requestJson('POST', '/api/users', ['email' => 'nao-e-email', 'password' => '123'], $token);

        self::assertResponseStatusCodeSame(422);
    }
}
