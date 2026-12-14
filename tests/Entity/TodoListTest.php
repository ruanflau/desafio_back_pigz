<?php

namespace App\Tests\Entity;

use App\Entity\Task;
use App\Entity\TodoList;
use App\Entity\User;
use PHPUnit\Framework\TestCase;

final class TodoListTest extends TestCase
{
    public function testDonoECompartilhadoTemAcessoEOutrosNao(): void
    {
        $dono = (new User())->setEmail('dono@pigz.com');
        $amigo = (new User())->setEmail('amigo@pigz.com');
        $estranho = (new User())->setEmail('estranho@pigz.com');

        $lista = new TodoList('Mercado', $dono);
        $lista->shareWith($amigo);

        self::assertTrue($lista->canBeAccessedBy($dono));
        self::assertTrue($lista->canBeAccessedBy($amigo));
        self::assertFalse($lista->canBeAccessedBy($estranho));
    }

    public function testNaoCompartilhaComODonoNemDuplica(): void
    {
        $dono = (new User())->setEmail('dono@pigz.com');
        $amigo = (new User())->setEmail('amigo@pigz.com');
        $lista = new TodoList('Mercado', $dono);

        $lista->shareWith($dono)->shareWith($amigo)->shareWith($amigo);

        self::assertCount(1, $lista->getSharedWith());
    }

    public function testConcluirEReabrirTarefa(): void
    {
        $lista = new TodoList('Mercado', (new User())->setEmail('dono@pigz.com'));
        $tarefa = new Task('Comprar café', $lista);

        self::assertCount(1, $lista->getTasks());
        self::assertFalse($tarefa->isDone());

        $tarefa->setDone(true);
        self::assertTrue($tarefa->isDone());
        self::assertNotNull($tarefa->getCompletedAt());

        $tarefa->setDone(false);
        self::assertFalse($tarefa->isDone());
        self::assertNull($tarefa->getCompletedAt());
    }

    public function testUsuarioSempreTemRoleUser(): void
    {
        $admin = (new User())->setRoles([User::ROLE_ADMIN]);

        self::assertContains(User::ROLE_USER, $admin->getRoles());
        self::assertTrue($admin->isAdmin());
        self::assertFalse((new User())->isAdmin());
    }
}
