<?php

namespace App\Tests;

use App\Entity\User;
use Doctrine\ORM\EntityManagerInterface;
use Doctrine\ORM\Tools\SchemaTool;
use Symfony\Bundle\FrameworkBundle\KernelBrowser;
use Symfony\Bundle\FrameworkBundle\Test\WebTestCase;
use Symfony\Component\PasswordHasher\Hasher\UserPasswordHasherInterface;

/**
 * Base dos testes da API: recria o banco de teste a cada teste
 * e oferece atalhos para criar usuários, fazer login e chamar rotas JSON.
 */
abstract class ApiTestCase extends WebTestCase
{
    protected const SENHA = 'senha123';

    protected KernelBrowser $client;

    protected function setUp(): void
    {
        $this->client = static::createClient();

        $em = $this->em();
        $metadata = $em->getMetadataFactory()->getAllMetadata();
        $tool = new SchemaTool($em);
        $tool->dropSchema($metadata);
        $tool->createSchema($metadata);
    }

    protected function em(): EntityManagerInterface
    {
        return static::getContainer()->get(EntityManagerInterface::class);
    }

    protected function createUser(string $email, bool $admin = false): User
    {
        $user = (new User())->setEmail($email)->setRoles($admin ? [User::ROLE_ADMIN] : []);
        $hasher = static::getContainer()->get(UserPasswordHasherInterface::class);
        $user->setPassword($hasher->hashPassword($user, self::SENHA));

        $this->em()->persist($user);
        $this->em()->flush();

        return $user;
    }

    /** Faz login e devolve o token JWT */
    protected function login(string $email, string $password = self::SENHA): string
    {
        $data = $this->requestJson('POST', '/api/login', ['email' => $email, 'password' => $password]);
        self::assertResponseIsSuccessful();

        return $data['token'];
    }

    /**
     * @param array<string, mixed>|null $body
     *
     * @return array<mixed>|null corpo da resposta decodificado
     */
    protected function requestJson(string $method, string $uri, ?array $body = null, ?string $token = null): ?array
    {
        $headers = ['CONTENT_TYPE' => 'application/json', 'HTTP_ACCEPT' => 'application/json'];
        if (null !== $token) {
            $headers['HTTP_AUTHORIZATION'] = 'Bearer '.$token;
        }

        $this->client->request($method, $uri, [], [], $headers, null === $body ? null : json_encode($body));

        $content = $this->client->getResponse()->getContent();

        return '' === $content ? null : json_decode($content, true);
    }
}
